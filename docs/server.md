# Setting up the server

[ADR 0003](adr/0003-one-small-server-runs-everything.md) explains the choices behind Tally's server, and [ADR 0004](adr/0004-the-database-runs-beside-the-app-without-backups.md) those behind its database. This guide covers three tasks:

- [Setting up with Terraform](#setting-up-with-terraform): the preferred way to create the server when nothing exists yet. At the end, the page opens over HTTPS, and merging a change to `main` updates it.
- [Rebuilding with Terraform](#rebuilding-with-terraform): replacing a running server with a new one at the same address, without losing the way back.
- [Setting up by hand](#setting-up-by-hand): the same server created in the AWS console, for when Terraform can't be used.

A server set up before Tally had a database needs [a few steps by hand](#adding-the-database-to-an-older-server) first. [Reaching the database](#reaching-the-database) shows how to look inside it, and [importing a file](#importing-a-file) how to add records to it.

Use one method per server. Terraform doesn't know about a server created by hand, and it undoes changes made by hand to a server it created.

Run commands on your own computer, from the root of this repository, unless a step says "on the server". Keep keys, the account number and the plan's end date out of this repository. Variables such as `$SERVER` are lost when the terminal closes, so set them again in a new one.

## Setting up with Terraform

Terraform creates the key pair, firewall, server and fixed address from the files in `terraform/`. A startup script prepares the server, and the normal deployment installs Tally.

### Prepare the account and tools

1. Prepare the AWS account as in [step 1 of setting up by hand](#1-prepare-the-aws-account).
2. Install Terraform and check that its version is 1.17 or later. You also need the AWS CLI and the GitHub CLI.

   ```bash
   brew tap hashicorp/tap
   brew install hashicorp/tap/terraform
   terraform version
   ```

3. Sign in to AWS. The login is temporary, so sign in again when a command says that it has expired. The region should be `us-east-2`:

   ```bash
   aws login
   aws configure get region
   ```

### Create the SSH keys

Create your own key, and a separate key for GitHub's deployments, so that GitHub's access can be removed without affecting yours. Choose a passphrase for your own key. GitHub's key has none, because nobody is there to type it during a deployment.

```bash
ssh-keygen -t ed25519 -f ~/.ssh/tally -C tally
ssh-keygen -t ed25519 -N "" -f ~/.ssh/tally-deploy -C tally-deploy
```

Only the public halves, the files ending in `.pub`, go to AWS.

### Create the state bucket

Terraform records which AWS resources it manages in a state file. The file is kept in S3, so it survives the loss of your computer. Terraform can't keep its state in a bucket that it creates itself, so this bucket is created by hand, once. Bucket names are unique across AWS, so the name includes the account number.

```bash
BUCKET=tally-terraform-state-$(aws sts get-caller-identity --query Account --output text)
aws s3api create-bucket --bucket $BUCKET --create-bucket-configuration LocationConstraint=us-east-2
aws s3api put-public-access-block --bucket $BUCKET --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-versioning --bucket $BUCKET --versioning-configuration Status=Enabled
```

Versioning keeps earlier copies of the state, so that a damaged one can be replaced. Check the settings: the first command should show four `True` values, and the second `Enabled`.

```bash
aws s3api get-public-access-block --bucket $BUCKET --output text
aws s3api get-bucket-versioning --bucket $BUCKET --output text
```

### Fill in the settings

Both files are ignored by git, because they hold values for one account.

```bash
echo "bucket = \"$BUCKET\"" > terraform/backend.hcl
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
```

In `terraform/terraform.tfvars`, paste the contents of `~/.ssh/tally.pub` and `~/.ssh/tally-deploy.pub`, and set `attach_fixed_address = true`, because there is no other server to test against. Then connect Terraform to the bucket:

```bash
terraform -chdir=terraform init -backend-config=backend.hcl
```

### Create the server

```bash
terraform -chdir=terraform plan
```

The plan should end with `5 to add, 0 to change, 0 to destroy`: the key pair, firewall, server, fixed address and the link between the address and the server. Then create them. Check the plan again, and type `yes`:

```bash
terraform -chdir=terraform apply
SERVER=$(terraform -chdir=terraform output -raw fixed_address)
NEW=$(terraform -chdir=terraform output -raw server_id)
```

`terraform/setup-server.sh` runs the first time the server starts. It adds a swap file, installs Docker, creates the secret key and the database password on the server, and allows GitHub's key, which it does last. Neither the secret key, the password nor anything else secret passes through Terraform.

The server is protected twice. AWS refuses to delete it while termination protection is on, and Terraform refuses any plan that would delete or replace it.

### Check the server's identity

Before trusting the server, check its identity. Ubuntu prints it in the server's log once the startup script has ended, and AWS passes the log on, so an impostor can't answer in its place. Wait a few minutes after the apply, then:

```bash
IDENTITY=$(aws ec2 get-console-output --instance-id $NEW --latest --query Output --output text | tr -d '\r' | grep -o 'ssh-ed25519 AAAA[^ ]*' | tail -1)
echo "$IDENTITY"
```

If it's empty, wait a minute and repeat both lines. Do this before the server restarts for the first time: AWS keeps only the newest 64 KB of the log, so the identity soon scrolls out of it.

Trust the identity, and check that the startup script finished. Expect `status: done`, a `/swapfile` of `1024M`, and a `.env` that only its owner can read (`-rw-------`):

```bash
echo "$SERVER $IDENTITY" >> ~/.ssh/known_hosts
ssh -i ~/.ssh/tally ubuntu@$SERVER "cloud-init status --long; swapon --show; ls -l tally/.env"
```

If the status is `error`, read `/var/log/cloud-init-output.log` on the server. Then check that a password login is refused. It should say `Permission denied (publickey)` without asking for a password:

```bash
ssh -o PubkeyAuthentication=no -o PreferredAuthentications=password,keyboard-interactive ubuntu@$SERVER
```

### Let GitHub deploy

Create a GitHub environment named `production` that only `main` can use. Secrets stored in it can't be read by a workflow on another branch:

```bash
gh api --method PUT 'repos/{owner}/{repo}/environments/production' --input - <<'JSON'
{"deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true}}
JSON
gh api --method POST 'repos/{owner}/{repo}/environments/production/deployment-branch-policies' -f name=main
```

Add the address, GitHub's key and the identity that you checked. Deployments stop if the server does not match it. Then delete your copy of GitHub's private key, because only GitHub needs it:

```bash
gh secret set TALLY_ADDRESS --env production --body "$SERVER"
gh secret set SSH_KEY --env production < ~/.ssh/tally-deploy
gh secret set SSH_KNOWN_HOSTS --env production --body "$SERVER $IDENTITY"
gh secret list --env production
rm ~/.ssh/tally-deploy
```

Keep `~/.ssh/tally-deploy.pub`. A rebuilt server needs it. To take GitHub's access away later, see [removing GitHub's access](#removing-githubs-access).

### Deploy

The server downloads Tally's image without signing in, so the image must be public. A run of the **CI** workflow on `main` publishes it. If `main` has never had a run, merge a change to start one. Once its **Image** job has passed, open the repository's **Packages**, choose `tally`, and under **Package settings** check that its visibility is **Public**.

Then [repeat the newest deployment](#repeating-the-newest-deployment), and check the page and the redirect from HTTP to HTTPS. The `curl` command should show a `308` status and a `Location` that starts with `https://`:

```bash
bin/smoke https://$SERVER
curl --silent --head http://$SERVER
```

Check that the page comes back after a restart, as in [step 9 of setting up by hand](#9-check-that-it-survives-a-restart). Finally, check that AWS matches the files:

```bash
terraform -chdir=terraform plan
```

It should say `No changes. Your infrastructure matches the configuration.`

## Rebuilding with Terraform

A new server starts beside the current one, on a temporary address, and is tested there. Then the fixed address moves to it, and the current server is stopped but kept for a week, so that the move can be undone. The page is unavailable for a minute or two at the switch, while the new server gets its certificate.

The new server starts with an empty database. Records on the current server are not copied, because every record can be imported again ([ADR 0004](adr/0004-the-database-runs-beside-the-app-without-backups.md)). Import them again after the switch. Once Tally holds records that cannot be imported again, stop: these steps don't cover moving them.

### Get ready

Sign in with `aws login`, and make sure that `terraform/backend.hcl` and `terraform/terraform.tfvars` exist, as in [filling in the settings](#fill-in-the-settings). Then connect to the state and set the fixed address. If the current server was created by hand, set `SERVER` to its fixed address instead of using the output.

```bash
terraform -chdir=terraform init -backend-config=backend.hcl
SERVER=$(terraform -chdir=terraform output -raw fixed_address)
OLD=$(aws ec2 describe-addresses --public-ips $SERVER --query 'Addresses[0].InstanceId' --output text)
echo "address $SERVER, current server $OLD"
```

The new server must accept the key that GitHub already has. This should print `1`:

```bash
ssh -i ~/.ssh/tally ubuntu@$SERVER "grep -cF '$(cat ~/.ssh/tally-deploy.pub)' ~/.ssh/authorized_keys"
```

If it prints `0`, or you no longer have `~/.ssh/tally-deploy.pub`, create a new deployment key as in [creating the SSH keys](#create-the-ssh-keys), and put its public half in `terraform.tfvars`. Allow it on the current server too, and give it to GitHub, as in [step 10 of setting up by hand](#10-let-github-deploy). Then repeat the check.

Save the current server's identity. You need it to undo the switch. The file should not be empty:

```bash
ssh-keygen -F $SERVER | grep ssh-ed25519 > ~/.ssh/tally-old-identity
cat ~/.ssh/tally-old-identity
```

### Give Terraform the address

How you do this depends on how the current server was created.

**Created by Terraform.** First check that `terraform -chdir=terraform plan` shows no changes. Then make Terraform forget the current server and its link to the address:

```bash
terraform -chdir=terraform state rm 'aws_eip_association.tally[0]' aws_instance.tally
```

This only edits the state. The server keeps running and keeps the address, but Terraform no longer manages it, so the next apply creates a new one. You don't need to remove the guards against deletion.

**Created by hand.** Terraform must take over the existing address, because creating a new one would change Tally's address. Importing it only writes to the state:

```bash
ADDRESS_ID=$(aws ec2 describe-addresses --public-ips $SERVER --query 'Addresses[0].AllocationId' --output text)
terraform -chdir=terraform import aws_eip.tally $ADDRESS_ID
```

The key pair and firewall made by hand are left alone, and Terraform creates its own.

In both cases, set `attach_fixed_address = false` in `terraform/terraform.tfvars`, and check the plan:

```bash
terraform -chdir=terraform plan
```

It should end with `1 to add, 0 to change, 0 to destroy` if the current server was created by Terraform, or `3 to add, 1 to change, 0 to destroy` if it was created by hand. The change adds a name to the address. Stop if anything will be destroyed, if `aws_eip.tally` will be created, or if `aws_eip_association` appears.

### Create the new server

Run the apply, check the plan again, and type `yes`. Then save the new server's details:

```bash
terraform -chdir=terraform apply
NEW=$(terraform -chdir=terraform output -raw server_id)
TEMP=$(aws ec2 describe-instances --instance-ids $NEW --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
echo "new server $NEW, temporary address $TEMP"
```

Both servers are now called `tally`. Rename the current one, so that nobody deletes the wrong one:

```bash
aws ec2 create-tags --resources $OLD --tags Key=Name,Value=tally-old
```

Check that the new server has termination protection and an encrypted disk. Both should show `True`:

```bash
aws ec2 describe-instance-attribute --instance-id $NEW --attribute disableApiTermination --query DisableApiTermination.Value --output text
aws ec2 describe-volumes --filters Name=attachment.instance-id,Values=$NEW --query 'Volumes[0].Encrypted' --output text
```

Don't stop the new server before the switch, because its temporary address would change. Restarting it is fine.

### Check the new server's identity

Read `IDENTITY` as in [checking the server's identity](#check-the-servers-identity), using `$NEW`. Then trust it for the temporary address and check the startup script:

```bash
echo "$TEMP $IDENTITY" >> ~/.ssh/known_hosts
ssh -i ~/.ssh/tally ubuntu@$TEMP "cloud-init status --long; docker ps; swapon --show; ls -l tally/.env"
```

Expect `status: done`, no containers yet, a `/swapfile` of `1024M`, and a `.env` that only its owner can read.

### Deploy to the temporary address

Point GitHub at the new server. The identity is listed for both addresses, so that only `TALLY_ADDRESS` changes at the switch. From now until the switch, don't merge anything else, because a merge would deploy to the new server only.

```bash
gh secret set SSH_KNOWN_HOSTS --env production --body "$TEMP,$SERVER $IDENTITY"
gh secret set TALLY_ADDRESS --env production --body "$TEMP"
```

[Repeat the newest deployment](#repeating-the-newest-deployment). The deployment saves the temporary address in `.env`, and Caddy gets a certificate for it. Check both servers, then restart the new one, wait a minute, and check it again:

```bash
bin/smoke https://$TEMP
bin/smoke https://$SERVER
ssh -i ~/.ssh/tally ubuntu@$TEMP sudo reboot
bin/smoke https://$TEMP
```

Don't continue until the temporary address passes after the restart. So far the live page has not changed. To stop here, give GitHub the current server's details again:

```bash
gh secret set SSH_KNOWN_HOSTS --env production < ~/.ssh/tally-old-identity
gh secret set TALLY_ADDRESS --env production --body "$SERVER"
```

### Switch

Set `attach_fixed_address = true` in `terraform/terraform.tfvars`, and run the apply:

```bash
terraform -chdir=terraform apply
```

The plan should end with `1 to add, 0 to change, 0 to destroy`, and the resource added should be `aws_eip_association.tally[0]`. Only then type `yes`. The page is now unavailable until the next deployment ends. Give GitHub the fixed address and [repeat the newest deployment](#repeating-the-newest-deployment):

```bash
gh secret set TALLY_ADDRESS --env production --body "$SERVER"
```

The deployment saves the fixed address in `.env`, and Caddy gets a certificate for it without anyone logging in. Check the page, then replace the old identity on your computer:

```bash
bin/smoke https://$SERVER
ssh-keygen -R $SERVER
echo "$SERVER $IDENTITY" >> ~/.ssh/known_hosts
terraform -chdir=terraform plan
```

The plan should say `No changes. Your infrastructure matches the configuration.`

### Stop the old server

Check that the ID belongs to the server called `tally-old`, then stop it and check the page again:

```bash
aws ec2 describe-instances --instance-ids $OLD --query 'Reservations[0].Instances[0].Tags' --output text
aws ec2 stop-instances --instance-ids $OLD
bin/smoke https://$SERVER
```

A stopped server costs nothing by the hour, but its disk is still charged, at about $1.60 a month. Show when the new certificate started:

```bash
openssl s_client -connect $SERVER:443 </dev/null 2>/dev/null | openssl x509 -noout -startdate
```

Delete the old server no sooner than seven days after that date. By then the certificate has renewed itself at least once, and the new server has proved itself. Record the date in a ticket and a calendar.

### Undoing the switch

This works while the old server still exists. Start it, give it the address back and point GitHub at it again:

```bash
aws ec2 start-instances --instance-ids $OLD
aws ec2 wait instance-running --instance-ids $OLD
ADDRESS_ID=$(aws ec2 describe-addresses --public-ips $SERVER --query 'Addresses[0].AllocationId' --output text)
aws ec2 associate-address --instance-id $OLD --allocation-id $ADDRESS_ID --allow-reassociation
gh secret set SSH_KNOWN_HOSTS --env production < ~/.ssh/tally-old-identity
gh secret set TALLY_ADDRESS --env production --body "$SERVER"
```

[Repeat the newest deployment](#repeating-the-newest-deployment), which saves the fixed address on the old server again, and check the page. If the old server was stopped for more than a few days, Caddy gets a new certificate first.

Then set `attach_fixed_address = false` in `terraform/terraform.tfvars`, and check that `terraform -chdir=terraform plan` shows no changes. Otherwise the next apply moves the address back to the new server. On your computer, swap the identities too:

```bash
ssh-keygen -R $SERVER
cat ~/.ssh/tally-old-identity >> ~/.ssh/known_hosts
```

### Deleting the old server

On the recorded date, check the page and the certificate, then delete the old server. A server created by Terraform keeps AWS's termination protection after Terraform forgets it, so turn that off first:

```bash
aws ec2 modify-instance-attribute --instance-id $OLD --no-disable-api-termination
aws ec2 terminate-instances --instance-ids $OLD
```

Its disk is deleted with it. Don't delete the firewall called `tally` or the key pair called `tally-terraform`, because the new server uses them. If the old server was created by hand, also delete its own firewall group and key pair, after checking in the console that nothing else uses them.

## Setting up by hand

These steps create the same server in the AWS console. Use them only if Terraform can't be used.

### 1. Prepare the AWS account

1. Sign up for AWS and choose the **Free plan**. It ends after six months, or earlier if its credits run out. Note the end date somewhere private.
2. Turn on multi-factor sign-in for the root user, under **Security credentials**.
3. Switch the region, at the top right of the console, to **US East (Ohio) us-east-2**. Check it again just before launching the server, because a server can't be moved to another region afterwards. Each region is separate, so also check this first if something seems to be missing later.

### 2. Create an SSH key

Create the key on your computer, so that its private half never leaves it. Choose a passphrase when asked.

```bash
ssh-keygen -t ed25519 -f ~/.ssh/tally -C tally
```

In the console, open **EC2 > Key Pairs > Actions > Import key pair**. Name it `tally` and upload `~/.ssh/tally.pub`. Never upload the file without `.pub`.

### 3. Create the server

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

### 4. Give it a fixed address

Without this step, the address changes when the server is stopped and started.

1. Open **EC2 > Elastic IPs > Allocate Elastic IP address** and allocate one.
2. Select it, choose **Actions > Associate Elastic IP address**, and pick the `tally` instance.

Save the address for the commands below, replacing the example. Set it again whenever you open a new terminal:

```bash
SERVER=203.0.113.10
```

An address costs money even when no server is using it. Release it if you delete the server for good.

### 5. Connect for the first time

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

### 6. Install Docker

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

Connect again and add a swap file, as in [adding the database to an older server](#adding-the-database-to-an-older-server).

### 7. Add the configuration, key and version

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
echo "POSTGRES_PASSWORD=$(openssl rand -hex 32)" >> .env
echo "TALLY_VERSION=COMMIT" >> .env
echo "TALLY_ADDRESS=ADDRESS" >> .env
```

`umask 077` makes the file readable by its owner only. The key and password exist only on this server. If the key is lost, create a new one, which ends everyone's sessions. The database takes its password from this file only when its volume is first created, so don't change it afterwards.

### 8. Start Tally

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

Check that only Caddy is reachable from outside. On the server, `docker compose ps` should show `0.0.0.0:80` and `0.0.0.0:443` for `caddy`, only `3000/tcp` for `app` and only `5432/tcp` for `db`. An address in front of the app's or the database's port would mean it is published. Trying port 3000 from outside does not prove this, because the AWS firewall blocks it either way.

Then open `http://` followed by the address on a phone with Wi-Fi turned off, to check it from another network. The page should open over HTTPS without a warning.

### 9. Check that it survives a restart

On your computer, show the certificate's issuer, serial number and end date:

```bash
openssl s_client -connect $SERVER:443 </dev/null 2>/dev/null | openssl x509 -noout -issuer -serial -enddate
```

The issuer should be Let's Encrypt, and the end date about six days away. Note the serial number, then restart the server. On the server:

```bash
sudo reboot
```

Wait a minute, then run `bin/smoke https://$SERVER` again without logging in to the server. Show the certificate again: the serial number should be the same.

The certificate and its private key are in a Docker volume named `tally_caddy_data`, and the database in one named `tally_db_data`. Do not run `docker compose down --volumes`, which deletes both. Let's Encrypt issues at most five certificates a week for the same address, so deleting it repeatedly can leave the page without one.

### 10. Let GitHub deploy

After this step, each merge to `main` deploys itself. GitHub gets its own SSH key, so its access can be removed without affecting yours.

Create the key. It has no passphrase, because nobody is there to type one during a deployment:

```bash
ssh-keygen -t ed25519 -N "" -f ~/.ssh/tally-deploy -C tally-deploy
```

Allow it on the server. `restrict` turns off extras that a deployment does not need, such as port forwarding. The key can still run any command as `ubuntu`, so treat it as full access to the server:

```bash
echo "restrict $(cat ~/.ssh/tally-deploy.pub)" | ssh -i ~/.ssh/tally ubuntu@$SERVER 'cat >> ~/.ssh/authorized_keys'
```

Check that the new key works by itself. This should list the two containers:

```bash
ssh -i ~/.ssh/tally-deploy -o IdentitiesOnly=yes ubuntu@$SERVER docker ps
```

Create a GitHub environment named `production` that only `main` can use. Secrets stored in it can't be read by a workflow on another branch:

```bash
gh api --method PUT 'repos/{owner}/{repo}/environments/production' --input - <<'JSON'
{"deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true}}
JSON
gh api --method POST 'repos/{owner}/{repo}/environments/production/deployment-branch-policies' -f name=main
```

Add the three secrets. The last one is the server's identity, which you checked in step 5. Deployments stop if the server does not match it:

```bash
gh secret set TALLY_ADDRESS --env production --body "$SERVER"
gh secret set SSH_KEY --env production < ~/.ssh/tally-deploy
ssh-keygen -F $SERVER | grep ssh-ed25519 | gh secret set SSH_KNOWN_HOSTS --env production
```

`gh secret list --env production` should show all three. Then delete your copy of the private key, because only GitHub needs it:

```bash
rm ~/.ssh/tally-deploy
```

If you rebuild the server, repeat this step with a new key after checking the new identity in step 5. The environment already exists, so skip creating it.

#### Removing GitHub's access

This deletes only the deployment key. Your own key keeps working:

```bash
ssh -i ~/.ssh/tally ubuntu@$SERVER "sed -i '/ tally-deploy\$/d' ~/.ssh/authorized_keys"
```

To replace the key, remove the old one and repeat this step from the beginning.

## Adding the database to an older server

A server set up before Tally had a database lacks its password and a swap file. Terraform does not add them, because the startup script runs only on a new server. Add both before merging the change that adds the database. Without the password, the deployment fails before any container changes, and the current version keeps running.

On the server:

```bash
sudo fallocate --length 1G /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
echo "/swapfile none swap sw 0 0" | sudo tee --append /etc/fstab
swapon --show
cd ~/tally
echo "POSTGRES_PASSWORD=$(openssl rand -hex 32)" >> .env
grep -c POSTGRES_PASSWORD .env
```

`swapon --show` should list `/swapfile` with a size of `1024M`, and `grep` should print `1`. Run the commands once: repeating them adds a second line to `/etc/fstab` and a second password to `.env`. The line in `/etc/fstab` turns the swap file on after each restart.

After the next deployment, check that the database keeps its data, as in [reaching the database](#reaching-the-database).

## Reaching the database

The database is reachable only from the app's container, so connect through Docker on the server:

```bash
cd ~/tally
docker compose exec db psql --username tally tally_production
```

Type `\dt` to list the tables and `\q` to leave. The app creates the database and applies any new changes to its tables each time its container starts, so nothing needs to be run by hand after a deployment.

To check that data survives a restart, save a row, replace the containers and then restart the server, and read it again. New containers keep only what is in a named volume, and the new app container prepares the database again, as it does after a deployment:

```bash
docker compose exec db psql --username tally tally_production --command "CREATE TABLE restart_check AS SELECT now() AS saved_at"
docker compose up --detach --force-recreate app db
docker compose exec db psql --username tally tally_production --command "SELECT * FROM restart_check"
sudo reboot
```

Wait a minute, connect again, and repeat the `SELECT`, which should show the same time. Then remove the row's table:

```bash
cd ~/tally
docker compose exec db psql --username tally tally_production --command "DROP TABLE restart_check"
```

To see how much memory each container uses, run `docker stats --no-stream`. `free -h` shows how much of the swap file is in use. If swap is in use most of the time, the server is too small: see ADR 0004.

## Importing a file

`bin/import` sends a file from your computer to the import task in the app's container. The file passes through SSH on standard input, so it is never written to the server's disk. Check the file first by [importing it locally](../README.md#importing-files), which lists the same problems without touching the server.

Set `$SERVER` to the server's address, as when setting it up, then:

```bash
bin/import orders samples/orders.csv $SERVER
```

The first line of output names where the file is going. If it says "the copy on this computer", `$SERVER` was empty, so set it and run the command again. The server's identity must already be in `~/.ssh/known_hosts`, and the command asks for the passphrase of `~/.ssh/tally`. To use another key, set `TALLY_SSH_KEY` to its path.

A valid file prints how many orders were added. A rejected file prints every problem, saves nothing and exits with status 1. Importing the same file twice records it twice, and there is no way to undo an import yet.

To check what has been imported, run this on the server:

```bash
cd ~/tally
docker compose exec db psql --username tally tally_production --command "SELECT id, kind, file_name, row_count, created_at FROM imports ORDER BY id"
```

## Repeating the newest deployment

A repeated **Deploy** job reads the secrets again, so it deploys to the server that `TALLY_ADDRESS` names now. This repeats the newest run on `main`, whose **Image** job must have passed:

```bash
RUN=$(gh run list --workflow CI --branch main --event push --limit 1 --json databaseId --jq '.[0].databaseId')
JOB=$(gh run view $RUN --json jobs --jq '.jobs[] | select(.name == "Deploy") | .databaseId')
gh run rerun --job $JOB
gh run watch $RUN --exit-status
```

## Returning to the last good version

A failed **Deploy** job means the new version may be live but broken. Nothing is undone automatically.

1. Open the repository's **Actions** tab, choose **CI**, and find the newest run on `main` from before the problem whose **Deploy** job passed.
2. Open that run, point at **Deploy** in the list of jobs, and choose the re-run button beside it. This deploys that run's commit again, with its own Compose file and Caddyfile, and checks the live page.
3. Revert the bad change on `main` with a pull request. Until then, the next merge would deploy it again.

GitHub allows a run to be repeated for 30 days. If the last good run is older, its image is gone, or no earlier run has a **Deploy** job, skip to the third step: merging the revert builds and deploys a new, working version.

## Deploying by hand

If GitHub Actions is unavailable, deploy from your own computer. Check out the commit to run, because the Compose file and Caddyfile are copied from your checkout. Its image must already be published.

```bash
ssh-add ~/.ssh/tally
bin/deploy $SERVER $(git rev-parse HEAD)
bin/smoke https://$SERVER
```
