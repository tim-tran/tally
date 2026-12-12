# Roadmap

The first version ships in small iterations. Each one is deployed and usable before the next begins, and has its own spec. Terms are defined in [CONTEXT.md](../CONTEXT.md).

| # | Iteration | Done when |
|---|---|---|
| 1 | Skeleton | A single page runs in Docker on AWS, opens over HTTPS without a warning, comes back after a server restart, and updates when a change is merged |
| 2 | Import | The owner can upload the three files, one kind at a time, and see them on a Records page with a tab per file and totals at the top |
| 3 | Match sales | Orders are matched to charges, and the Records page shows which records are matched and which are left over |
| 4 | Ledger | Each matched sale is recorded as a balanced entry, including its fee and what the processor owes, on a read-only ledger page |
| 5 | Match money | Charges and refunds are matched to payouts and bank lines, allowing for fees, combined payouts and the waiting period. The ledger shows money reaching the bank, and anything unexplained becomes an exception |
| 6 | First proposals | The agent tells "customer charged twice" from "order never recorded", shows its evidence, or says it does not know. Each run is traced |
| 7 | Evals | Planted and held-out cases report correct causes, wrong causes and "I don't know" |
| 8 | All causes | The agent covers all seven causes, measured by the evals |
| 9 | Approve | Approving a proposal records its fix in the ledger |
| 10 | Reject and close | The owner can reject with a reason or close with a note, and see each exception's history |
| 11 | Late arrivals and metrics | Exceptions close by themselves when later records explain them, and metrics show how Tally is running |

## Iteration 1

One Rails page, with no database, React or Sidekiq until a later iteration needs them. Hosting and cost are explained in [ADR 0003](adr/0003-one-small-server-runs-everything.md).

1. Run the page in Docker locally.
2. Create the server by hand, write down the steps, and deploy once manually.
3. Deploy automatically when a change is merged. A deployment fails visibly if the page does not respond, and re-running the last good one restores it.

About a week after the first deployment, check that the certificate has renewed itself. Iteration 2 does not wait for this.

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

- Create the server with Terraform instead of by hand
- Undo an approved fix with an opposite entry that reopens the exception
- Recognise records that were already imported. Until then, importing a file twice records it twice
