# Roadmap

The first version ships in small iterations. Each one is deployed and usable before the next begins, and has its own spec. Terms are defined in [CONTEXT.md](../CONTEXT.md).

| # | Iteration | Done when |
|---|---|---|
| 1 | Skeleton | A single page runs in Docker on AWS, opens over HTTPS without a warning, comes back after a server restart, and updates when a change is merged |
| 2 | Import | A maintainer can import each of the three files on the server with one command, and see them on a Records page with a tab per file and totals at the top |
| 3 | Records in React | The Records page is rebuilt in React and TypeScript, reading the same records from a JSON API. Each request and its database queries appear as one trace |
| 4 | Uploads | The owner can upload the three files in the browser, one kind at a time. Uploading needs a password; viewing does not |
| 5 | Match sales | Orders are matched to charges, and the Records page shows which records are matched and which are left over |
| 6 | Ledger | Each matched sale is recorded as a balanced entry, including its fee and what the processor owes, on a read-only ledger page |
| 7 | Match money | Charges and refunds are matched to payouts and bank lines, allowing for fees, combined payouts and the waiting period. The ledger shows money reaching the bank, and anything unexplained becomes an exception |
| 8 | First proposals | The agent tells "customer charged twice" from "order never recorded", shows its evidence, or says it does not know. Each run is traced, with a span for each model call and tool call |
| 9 | Evals | Planted and held-out cases report correct causes, wrong causes and "I don't know" |
| 10 | All causes | The agent covers all seven causes, measured by the evals |
| 11 | Approve | Approving a proposal records its fix in the ledger |
| 12 | Reject and close | The owner can reject with a reason or close with a note, and see each exception's history |
| 13 | Late arrivals and metrics | Exceptions close by themselves when later records explain them, and metrics show how Tally is running |

## Iteration 1

One Rails page, with no database, React or Sidekiq until a later iteration needs them. Hosting and cost are explained in [ADR 0003](adr/0003-one-small-server-runs-everything.md).

1. Run the page in Docker locally.
2. Create the server by hand, write down the steps, and deploy once manually.
3. Deploy automatically when a change is merged. A deployment fails visibly if the page does not respond, and re-running the last good one restores it.
4. Introduce Terraform to manage infrastructure.

About a week after the first deployment, check that the certificate has renewed itself. Iteration 2 does not wait for this.

## Iteration 2

PostgreSQL arrives, and records are imported from the command line. There is no upload form, password or React until a later iteration needs them. Each step is deployed before the next begins and comes with its own sample file and documentation.

1. Run PostgreSQL in a container beside the app on the same server, with its data in a volume. The health check confirms the database answers. There are no backups yet; all data can be imported again.
2. Import orders with `bin/import orders <file>`, which streams the file to the server. A file with any invalid row is rejected whole, listing each bad line and why. The Records page shows an Orders tab and a summary of all three kinds.
3. Import processor activity: charges, refunds and payouts from one file. Add the Processor tab.
4. Import bank lines. Add the Bank tab.

Amounts are stored in whole cents and dates as calendar dates. Each import runs within the command and keeps the records, not the file.

### File formats

| File | Columns |
|---|---|
| Orders | `order_id, date, customer, description, amount` |
| Processor activity | `id, type, date, amount, fee, order_id, charge_id, payout_id` |
| Bank lines | `date, description, amount` |

In processor activity, `type` is `charge`, `refund` or `payout`. Charges and refunds name the payout they were paid in. A refund has a negative amount and names the charge it reverses. A charge's `order_id` may be blank. Bank lines never name a payout.

## Iteration 3

The Records page moves to React and TypeScript, with Rails serving a JSON API. There is no upload form or password until iteration 4.

1. Add a JSON API that returns each kind of record and the totals.
2. Rebuild the Records page in React and TypeScript, reading from the API, and remove the old page.
3. Trace requests with OpenTelemetry. Traces go through a Collector to a backend chosen in an ADR.

From here on, new work is traced as it arrives. When Sidekiq is introduced, a job's trace continues from where it was queued.

## Causes

| Cause | Fix in the ledger |
|---|---|
| Refund not recorded | Record the refund |
| Customer charged twice | Record that the shop owes the customer |
| Order never recorded | Record the missing sale |
| Different price agreed | Record the sale at the amount charged |
| Wrong amount charged | Record who owes the difference |
| Customer never paid | None; it never became a sale |
| Payout never arrived | None; the processor still owes it |

## Later

- Undo an approved fix with an opposite entry that reopens the exception
- Recognise records that were already imported. Until then, importing a file twice records it twice
