# One small server runs everything

Tally runs in Docker on a single EC2 `t4g.micro` server in US East (Ohio). Caddy sits in front of the app, serves HTTPS on the server's fixed IP address and renews the certificate. Merging to `main` makes GitHub Actions test the app, build its image, store it in GitHub's container registry and deploy it over SSH. This costs about US$11 a month at December 2026 prices: $6.13 for the server, $3.65 for its public address and $1.60 for a 20 GB disk.

Terraform creates the server, its firewall, its SSH key pair and its fixed address from the files in `terraform/`. A startup script prepares a new server, and the normal deployment installs Tally. Terraform's state is kept in a private, versioned S3 bucket in the same region, with locking, so that two changes can't run at once. The bucket is created once by hand. Only a maintainer applies changes, from their own computer, using a temporary AWS login. GitHub Actions only checks the files' format and validity, without access to AWS.

## Considered options

- **Fargate with a load balancer and managed database**: rejected because the load balancer, its addresses and the database cost about $38 a month before the app itself runs.
- **Lightsail**: cheaper at $7 for the same memory, but rejected because EC2 gives direct control of the network and firewall.
- **Canada (Central)**: about $1 a month more, and nothing requires the data to be stored in Canada.
- **A domain name**: not needed yet. Let's Encrypt issues certificates for IP addresses, but they last about six days, so renewal must be automatic.
- **Written setup steps only**: used for the first server. Replaced by Terraform, so that every rebuild produces the same server, and so that a plan shows where AWS differs from the files.
- **Applying changes from GitHub Actions**: postponed. It would give GitHub a role in the AWS account, and changes are rare.

## Consequences

- If the server fails, Tally is offline until it is restarted or rebuilt with Terraform.
- Changes made in the AWS console are undone by the next `terraform apply`, so changes to these resources go through the files.
- The state bucket is not managed by Terraform. If it is lost, each resource must be imported again.
- SSH is open to any address because GitHub's build machines have no fixed one. Only keys are accepted, and GitHub has its own key that can be revoked separately.
- The AWS account is on the Free plan, which closes it after six months or when its credits run out. Tally goes offline then unless the account is upgraded.
