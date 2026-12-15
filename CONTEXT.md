# Tally

Tally reconciles a shop's orders, payment processor activity and bank activity, and keeps a trusted record of what happened to the money.

## Language

### Records

**Order**:
The shop's own record that a customer bought something.
_Avoid_: Purchase, transaction

**Processor**:
The company that collects card payments for the shop, keeps a fee, and sends on the rest.
_Avoid_: Gateway, payment provider

**Charge**:
One card payment the processor collected from a customer.
_Avoid_: Payment, transaction

**Refund**:
Money returned to a customer through the processor.
_Avoid_: Reversal, chargeback

**Payout**:
One transfer of money from the processor to the shop's bank account, covering one or more charges and refunds.
_Avoid_: Settlement, batch

**Bank line**:
One entry on the shop's bank statement.
_Avoid_: Bank transaction

**Import**:
One file of records added to Tally at one time. Each import holds one kind of file: orders, processor activity or bank lines.
_Avoid_: Upload, batch

**Sale**:
An order and a charge that agree, counted from the day of the order. An order with no charge is not yet a sale.
_Avoid_: Order, when no charge has been found

### Reconciliation

**Reconciliation**:
Working out whether the shop's records of the same money agree and, where they don't, why.

**Match**:
A set of records that the matching rules fully explain. It is recorded in the ledger without review.
_Avoid_: Pair, link

**In transit**:
Money the shop has earned that the processor still owes it.
_Avoid_: Pending, missing

**Waiting period**:
How long after the day of the order Tally waits for the charge and the money to arrive before raising an exception.
_Avoid_: Timeout, grace period

**Exception**:
A mismatch that the matching rules could not explain. It needs investigating and is not necessarily an error. It closes by itself if later records fully explain it.
_Avoid_: Error, failure

### Review

**Owner**:
The person who runs the shop and decides what happens to each exception.
_Avoid_: User, reviewer, bookkeeper

**Cause**:
The reason behind an exception, chosen from a fixed list. Each cause has a known fix.
_Avoid_: Diagnosis, category

**Proposal**:
The agent's suggested cause and fix for an exception, awaiting the owner's decision. An exception has no proposal when the agent cannot explain it, and loses its proposal if later records explain it first.
_Avoid_: Correction, answer

**Approval**:
The owner's decision to accept a proposal and record its fix in the ledger. It never moves money.
_Avoid_: Confirmation

**Rejection**:
The owner's decision to decline a proposal, kept with their reason. The exception stays open.
_Avoid_: Dismissal

**Closed without a fix**:
An exception the owner has ended with a note, leaving the ledger uncorrected.
_Avoid_: Resolved, dismissed

### Books

**Ledger**:
The shop's trusted record of its money, made of entries whose two sides always balance. Entries are never edited or deleted; a fix is a new entry dated the day it is approved.
_Avoid_: Database, log
