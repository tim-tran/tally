# The database runs beside the app, without backups

PostgreSQL runs as a third container on the server from [ADR 0003](0003-one-small-server-runs-everything.md), beside Caddy and the app. Its data is kept in a named Docker volume on the server's disk, so it survives new containers, deployments and restarts. It shares a network with the app only, so Caddy, the one container reachable from the internet, cannot reach it. Its password is created on the server and kept in the same environment file as the app's secret key.

The server has 1 GB of memory for all three containers. PostgreSQL is set to reserve less memory than usual and to accept at most 20 connections, and the server has a 1 GB swap file, so that a short peak makes Tally slower rather than stopping a program.

There are no backups. Every record is invented and can be imported again from the sample files.

## Considered options

- **A managed database (Amazon RDS)**: rejected for now. The smallest PostgreSQL instance in the same region costs about US$14 a month with 20 GB of storage (December 2026 prices), more than the rest of the hosting together. It would bring automatic backups and updates, which Tally does not need yet.
- **A larger server**: not needed yet. If the database and the app run out of memory even with the swap file, the server size in ADR 0003 is revisited, rather than moving the database elsewhere.
- **Nightly backups to S3**: postponed until Tally holds records that cannot be imported again.

## Consequences

- If the server's disk is lost, or the volume is deleted with `docker compose down --volumes`, every record is gone and must be imported again.
- The database and the app compete for the same memory and CPU, so a slow query can slow the page down.
- The password in the environment file is used only when the volume is first created. Changing it there later does not change the database's password, and the app can no longer connect.
- This must be revisited before approved fixes are stored in the ledger. Those are decisions made by a person and cannot be imported again, so they need backups.
