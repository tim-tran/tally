# Setting up the server

These steps create Tally's server from nothing. [ADR 0003](adr/0003-one-small-server-runs-everything.md) explains the choices. At the end, the page opens at the server's address over HTTPS. Automatic deployment is not set up yet.

Run commands on your own computer, from the root of this repository, unless a step says "on the server". Keep keys, the account number and the plan's end date out of this repository.

## 1. Prepare the AWS account

1. Sign up for AWS and choose the **Free plan**. It ends after six months, or earlier if its credits run out. Note the end date somewhere private.
2. Turn on multi-factor sign-in for the root user, under **Security credentials**.
3. Switch the region, at the top right of the console, to **US East (Ohio) us-east-2**. Check it again just before launching the server, because a server can't be moved to another region afterwards. Each region is separate, so also check this first if something seems to be missing later.

## 2. Create an SSH key

Create the key on your computer, so that its private half never leaves it. Choose a passphrase when asked.

```bash
ssh-keygen -t ed25519 -f ~/.ssh/tally -C tally
```

In the console, open **EC2 > Key Pairs > Actions > Import key pair**. Name it `tally` and upload `~/.ssh/tally.pub`. Never upload the file without `.pub`.

## 3. Create the server

Open **EC2 > Instances > Launch instances** and set:

| Setting | Value |
|---|---|
| Name | `tally` |
| Image | Ubuntu Server 26.04 LTS |
| Architecture | 64-bit (Arm). Tally's image is built only for ARM |
| Instance type | `t4g.micro` |
| Key pair | `tally` |
| Security group | Create a new one that allows SSH, HTTPS and HTTP, each from anywhere (`0.0.0.0/0`) |
| Storage | 20 GiB, gp3 |
| Advanced details > Credit specification | Standard. The default, Unlimited, charges extra for long periods of heavy CPU use |

After launching, open the instance's **Security** tab. The inbound rules should list ports 22, 80 and 443 and nothing else.

## 4. Give it a fixed address

Without this step, the address changes when the server is stopped and started.

1. Open **EC2 > Elastic IPs > Allocate Elastic IP address** and allocate one.
2. Select it, choose **Actions > Associate Elastic IP address**, and pick the `tally` instance.

Save the address for the commands below, replacing the example. Set it again whenever you open a new terminal:

```bash
SERVER=203.0.113.10
```

An address costs money even when no server is using it. Release it if you delete the server for good.

## 5. Connect for the first time

```bash
ssh -i ~/.ssh/tally ubuntu@$SERVER
```

SSH shows the server's fingerprint and asks whether to continue. Compare it with the ED25519 fingerprint in the console, under **Actions > Monitor and troubleshoot > Get system log**, and continue only if they match. The log can take a few minutes to appear.

If you rebuilt the server and kept its address, SSH warns that the identity has changed. Remove the old one with `ssh-keygen -R $SERVER`, then connect again.

Type `exit` to return to your computer, then check that a password login is refused:

```bash
ssh -o PubkeyAuthentication=no -o PreferredAuthentications=password,keyboard-interactive ubuntu@$SERVER
```

It should say `Permission denied (publickey)` without asking for a password.

## 6. Install Docker

On the server:

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y docker.io docker-compose-v2
sudo systemctl enable --now docker
sudo usermod -aG docker ubuntu
mkdir -p ~/tally
exit
```

`enable` starts Docker whenever the server starts, and Docker then starts Tally. `usermod` lets the `ubuntu` user run Docker without `sudo`, from the next login.

## 7. Add the configuration, key and version

Copy the Compose file and Caddy's configuration to the server:

```bash
scp -i ~/.ssh/tally compose.yaml Caddyfile ubuntu@$SERVER:tally/
```

Find the version to run. It is the newest commit on `main` whose CI run has passed, because that run publishes the image:

```bash
gh run list --workflow CI --branch main --event push --status success --limit 1 --json headSha --jq '.[0].headSha'
```

Without the GitHub CLI, open the repository's **Actions** tab and copy the full commit from the newest passing run on `main`.

Connect again. On the server, create the secret key, then set the version and address. Replace `COMMIT` with the full commit and `ADDRESS` with the server's fixed address, without `https://`:

```bash
cd ~/tally
(umask 077 && echo "SECRET_KEY_BASE=$(openssl rand -hex 64)" > .env)
echo "TALLY_VERSION=COMMIT" >> .env
echo "TALLY_ADDRESS=ADDRESS" >> .env
```

`umask 077` makes the file readable by its owner only. The key exists only on this server. If it is lost, create a new one, which ends everyone's sessions.

## 8. Start Tally

On the server:

```bash
cd ~/tally
docker compose up --detach
docker compose ps
```

The images are public, so Docker downloads them without signing in. Caddy then gets a certificate from Let's Encrypt, which usually takes a few seconds. Let's Encrypt connects to the server to check the address, so port 80 or 443 must be open.

On your computer:

```bash
bin/smoke https://$SERVER
```

This also fails if the certificate is not valid for the address. If it fails, read Caddy's log on the server with `docker compose logs caddy`. Fix the cause before trying again, because Let's Encrypt limits failed attempts.

Check that HTTP redirects to HTTPS. This should show a `308` status and a `Location` starting with `https://`:

```bash
curl --silent --head http://$SERVER
```

Check that only Caddy is reachable from outside. On the server, `docker compose ps` should show `0.0.0.0:80` and `0.0.0.0:443` for `caddy`, and only `3000/tcp` for `app`. An address in front of the app's port would mean it is published. Trying port 3000 from outside does not prove this, because the AWS firewall blocks it either way.

Then open `http://` followed by the address on a phone with Wi-Fi turned off, to check it from another network. The page should open over HTTPS without a warning.

## 9. Check that it survives a restart

On your computer, show the certificate's issuer, serial number and end date:

```bash
openssl s_client -connect $SERVER:443 </dev/null 2>/dev/null | openssl x509 -noout -issuer -serial -enddate
```

The issuer should be Let's Encrypt, and the end date about six days away. Note the serial number, then restart the server. On the server:

```bash
sudo reboot
```

Wait a minute, then run `bin/smoke https://$SERVER` again without logging in to the server. Show the certificate again: the serial number should be the same.

The certificate and its private key are in a Docker volume named `tally_caddy_data`. Do not run `docker compose down --volumes`, which deletes it. Let's Encrypt issues at most five certificates a week for the same address, so deleting it repeatedly can leave the page without one.

## Running another version

Change `TALLY_VERSION` in `~/tally/.env` on the server, then run `docker compose up --detach` in that folder. If `compose.yaml` or `Caddyfile` has changed too, copy both again first, as in step 7. After changing `Caddyfile`, also run `docker compose restart caddy`, because Caddy reads it only when it starts.
