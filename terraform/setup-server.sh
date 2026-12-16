#!/usr/bin/env bash
# Prepares a new server for Tally. Runs once, as root, the first time the server starts.
# Terraform fills in the deployment key.

set -euo pipefail

# Nobody is there to answer questions.
export DEBIAN_FRONTEND=noninteractive

# Caddy, the app and PostgreSQL share 1 GB of memory. With a swap file, Linux can move
# memory that is rarely used to disk when it runs short, which is slower but keeps every
# program running. Without one, it stops a program instead. The line in /etc/fstab turns
# it on again after each restart. See ADR 0004.
fallocate --length 1G /swapfile
chmod 600 /swapfile
mkswap /swapfile
swapon /swapfile
echo "/swapfile none swap sw 0 0" >> /etc/fstab

# The timeout waits for any other program that is installing packages.
apt-get update
apt-get -o DPkg::Lock::Timeout=300 --yes upgrade
apt-get -o DPkg::Lock::Timeout=300 --yes install docker.io docker-compose-v2
systemctl enable --now docker
usermod --append --groups docker ubuntu

# The secret key and database password are created here so that they exist only on this server.
install --directory --owner ubuntu --group ubuntu /home/ubuntu/tally
(
  umask 077
  echo "SECRET_KEY_BASE=$(openssl rand -hex 64)" > /home/ubuntu/tally/.env
  echo "POSTGRES_PASSWORD=$(openssl rand -hex 32)" >> /home/ubuntu/tally/.env
)
chown ubuntu:ubuntu /home/ubuntu/tally/.env

# Last, so that GitHub can deploy only once everything above has worked.
echo "restrict ${deploy_public_key}" >> /home/ubuntu/.ssh/authorized_keys
