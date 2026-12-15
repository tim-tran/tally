# One small server runs everything

Tally runs in Docker on a single EC2 `t4g.micro` server in US East (Ohio). Caddy sits in front of the app, serves HTTPS on the server's fixed IP address and renews the certificate. Merging to `main` makes GitHub Actions test the app, build its image, store it in GitHub's container registry and deploy it over SSH. This costs about US$11 a month at December 2026 prices: $6.13 for the server, $3.65 for its public address and $1.60 for a 20 GB disk.

## Terraform

Terraform will be used to manage infrastructure and keep it reproducible.

- manages server settings, firewall
- state stored in S3 bucket.
- only admin user can apply

## Considered options

- **Fargate with a load balancer and managed database**: rejected because the load balancer, its addresses and the database cost about $38 a month before the app itself runs.
- **Lightsail**: cheaper at $7 for the same memory, but rejected because EC2 gives direct control of the network and firewall.
- **Canada (Central)**: about $1 a month more, and nothing requires the data to be stored in Canada.
- **A domain name**: not needed yet. Let's Encrypt issues certificates for IP addresses, but they last about six days, so renewal must be automatic.

## Consequences

- If the server fails, Tally is offline until it is restarted or rebuilt from the setup steps.
- SSH is open to any address because GitHub's build machines have no fixed one. Only keys are accepted, and GitHub has its own key that can be revoked separately.
- The AWS account is on the Free plan, which closes it after six months or when its credits run out. Tally goes offline then unless the account is upgraded.
