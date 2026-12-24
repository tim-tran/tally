# Tally

An AI-powered reconciliation desk for a made-up fantasy potions shop. It matches sales, processor payouts and bank lines, explains the mismatches, and lets a person approve or reject each proposed fix.

## Problem Description
A shop has three records of the same money and they rarely agree:
1. **Orders**: what the shop thinks it sold.
2. **Processor payouts**: a company like Stripe or Square that handles card payments for the shop and may deduct a transaction fee.
3. **Bank lines**: what actually arrived in the shop owner's bank account.

Example: the shop makes two sales, $100 and $50. The processor keeps $3.20 and $1.75 in fees, then sends one deposit of $145.05. The shop's records say $150, so someone has to explain the $4.95 gap. Working out gaps like this is called **reconciliation**. This is what Tally solves.

## How Tally Solves It
1. 3 imported files containing transactions from shop orders, processor payouts and bank lines are uploaded.
2. Hardcoded rules are applied to the transactions in order to reconcile them.
3. Transactions that were unable to be explained by the rules are given to an AI agent to resolve. The AI agent proposes explanations.
4. A human reviewer accepts or rejects the AI agent's explanations.

Transactions that the rules fully explain are added to a double-entry ledger automatically. The AI agent's fixes are added only after a person approves them. A human-curated eval test suite measures the AI's effectiveness. The transactions and review interface are viewed in the web browser.

## Scenario
One shop, one payment processor (2.9% + 30 cents per sale), one bank account. All data is invented.

## Mismatch cases to cover
- Processor fee taken out of a deposit
- Several sales paid out in one batched deposit
- Refund missing from the shop's records
- Customer charged twice
- Timing delay across a period end
- Customer paid the wrong amount
- Payment missing after two weeks

## First version
In:
- CSV import of orders, processor payouts and bank lines
- Plain-code matching for the easy cases (fees follow a formula, no AI needed)
- Agent that proposes a cause and a fix for the rest; it can only propose
- React + TypeScript exceptions screen: approve or reject each proposal
- Double-entry ledger; rule-explained transactions are recorded automatically, agent fixes only once approved
- Read-only ledger page
- Evals: planted messy cases plus a held-out set never tuned against; report correct matches and wrong fixes
- OpenTelemetry tracing and metrics
- Docker, deployed to AWS

Out: live bank connections, multiple currencies, multiple users, payroll review.

## Stack
Rails, PostgreSQL, Sidekiq, REST API, React, TypeScript, Docker, AWS, OpenTelemetry.

## Running locally
You need Docker. This builds the production image and starts Tally at http://localhost:3000, with its own PostgreSQL database:

```bash
bin/start
```

The tests and `bin/rails server` need only the database, which `bin/setup` and `bin/ci` start. It keeps its data between runs. Stop it when you're done:

```bash
docker compose -f compose.local.yaml stop
```

It listens on port 5433, reachable from this computer only, so it doesn't clash with a PostgreSQL installed directly. It needs no password.

The other commands:

| Command | What it does |
|---|---|
| `bin/setup` | Installs the gems, starts the database and prepares it, then starts the app at http://localhost:3000. `--skip-server` stops before the app. |
| `bin/ci` | Runs `bin/setup --skip-server`, then the tests, style checks and security scans. Needs Docker and the Ruby version in `.ruby-version`. |
| `bin/smoke http://localhost:3000` | Checks that a running copy responds correctly, including that it can reach its database. |
| `bin/smoke-image tally` | Checks that the image refuses to start without its secret key or its database password. |
| `bin/import KIND FILE [SERVER]` | Imports a file, into the development database or, given a server, into Tally on it. See [Importing files](#importing-files). |

## Importing files
Records reach Tally as CSV files, one kind of record per file. Only orders can be imported so far. `samples/` has a file of invented records for each kind.

To import a file into the development database, the one `bin/rails server` uses, start the database with `bin/setup` and run:

```bash
bin/import orders samples/orders.csv
```

It prints how many orders it added. If any row is invalid, nothing from the file is saved. Instead it lists every problem, each with its line number and reason, counting the header as line 1, and exits with status 1. Fix the file and import it again. Importing the same file twice records it twice.

An orders file must have exactly this header, with no spaces:

```text
order_id,date,customer,description,amount
```

- Every field is required. Quote a field that contains a comma: `"Elixir of focus, large"`.
- `date` is a calendar date in YYYY-MM-DD form, such as `2026-11-02`.
- `amount` is in dollars, with at most two decimal places and no sign, symbol or thousands separator, such as `12.50`.
- Empty lines are skipped.

Try a file here before [importing it on the server](docs/server.md#importing-a-file).

## Running on a server
[Setting up the server](docs/server.md) covers creating the server, starting Tally on it, deploying automatically and returning to an earlier version. Merging to `main` deploys with `bin/deploy`.

## Stretch goals (in order)
1. Kafka live feed: duplicates, out-of-order events, bad messages set aside, replay without double-posting.
2. Rules learned from approvals, month-end report.
3. Agentic payroll review on the same ledger.
4. Replace the REST API with a GraphQL API.

## Glossary
- Ledger
- Double-entry
