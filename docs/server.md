# Setting up the server

These steps create Tally's server from nothing. [ADR 0003](adr/0003-one-small-server-runs-everything.md) explains the choices. At the end, the page opens at the server's address over plain HTTP. HTTPS through Caddy and automatic deployment are not set up yet, so nothing answers on port 443.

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

## 7. Add the Compose file, key and version

Copy the Compose file to the server:

```bash
scp -i ~/.ssh/tally compose.yaml ubuntu@$SERVER:tally/
```

Find the version to run. It is the newest commit on `main` whose CI run has passed, because that run publishes the image:

```bash
gh run list --workflow CI --branch main --event push --status success --limit 1 --json headSha --jq '.[0].headSha'
```

Without the GitHub CLI, open the repository's **Actions** tab and copy the full commit from the newest passing run on `main`.

Connect again. On the server, create the secret key and set the version, replacing `COMMIT` with the full commit:

```bash
cd ~/tally
(umask 077 && echo "SECRET_KEY_BASE=$(openssl rand -hex 64)" > .env)
echo "TALLY_VERSION=COMMIT" >> .env
```

`umask 077` makes the file readable by its owner only. The key exists only on this server. If it is lost, create a new one, which ends everyone's sessions.

## 8. Start Tally

On the server:

```bash
cd ~/tally
docker compose up --detach
docker compose ps
```

The image is public, so Docker downloads it without signing in. If the page does not respond, read the log with `docker compose logs`.

On your computer:

```bash
bin/smoke http://$SERVER
```

Then open `http://` followed by the address on a phone with Wi-Fi turned off, to check it from another network.

## 9. Check that it survives a restart

On the server:

```bash
sudo reboot
```

Wait a minute, then run `bin/smoke http://$SERVER` again without logging in to the server.

## Running another version

Change `TALLY_VERSION` in `~/tally/.env` on the server, then run `docker compose up --detach` in that folder. If `compose.yaml` has changed too, copy it again first, as in step 7.
