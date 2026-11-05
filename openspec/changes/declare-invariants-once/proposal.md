Deferred: its only platform consumer, billing, opts out (design D9) and already holds the rule in a check constraint (`lagrange_billing/lib/lagrange/billing/credit_grant.ex:20-24`). Build it when a product declares its first register rule.

## Why

The framework already has one path for contracts: an action's `ensures`
(`lagrange_resource/lib/lagrange/resource/verification.ex:57-72`) and a flow
step's `requires`, `ensures` and `invariant`
(`lagrange_engine/lib/lagrange/engine/flow/checks.ex:16-29`) all run through
`Lagrange.Verification.Runtime.check/5`
(`lagrange_resource/lib/lagrange/verification/runtime.ex:36-60`). Each sees
one result. A violation is operator telemetry that never changes the work
(`verification/FR-005`).

A rule about many rows has no declaration. Billing keeps "a grant never
goes below zero, and a credit is never both drawn and billed" by hand: an
advisory lock and a settle function
(`packages/lagrange_billing/lib/lagrange/billing/credit_packs.ex:248-275`),
with no generated test and no reconciliation. An accounting product (RESHER)
plans the same shape for every register: a stock balance that is never
negative, now or at any position in its history; totals that equal the fold
of their movements. Each rule is written four times there: the check in
the posting transaction, a property-test oracle, a nightly reconciliation,
and the message a person reads.

Both are business rules, not contracts. Going ahead on a violated one is a
wrong charge or a wrong quantity, the harm the user rule lets the platform
refuse. Whether to refuse or to accept and report is often the tenant's
setting, not the code's.

## What Changes

- **An `invariants` section for resources** in `lagrange_resource`. An
  `invariant` names the rows it is about (`on`), a condition each row holds
  (`holds`, an Ash expression), the actions that can break it (`after`),
  how to find the rows an action touched (`keys`, optional), how it is
  enforced (`enforce`: `:refuse`, `:report` or `:off`, or a product
  callback resolving one per tenant) and the text a person reads
  (`explain`). An optional `scan` module checks a condition that must hold
  at every position of a history, which one query over current rows cannot
  express.
- **In the writing transaction.** After a listed action, the touched rows
  that break `holds` are read in one query. `:refuse` rolls the action back
  with the explained message as a field-free error. `:report` commits and
  hands one issue per broken row to the product's issue sink after the
  transaction.
- **An issue sink port.** Reported violations and reconciliation findings
  reach a product module that implements one callback. The product shows
  them to the tenant; operator violations (`verification/FR-005`) are
  unchanged.
- **Reconciliation.** A platform sweep reads every row of every declared
  invariant per tenant on the product's schedule and reports what breaks,
  one open issue per invariant and row.
- **A derived property test.** For each declared invariant, the test kit
  runs generated sequences of the `after` actions and asserts that the
  keyed check and a full scan of `on` agree, that a refusal left no row
  written, and that a report never refused.
- **One vocabulary.** Contracts (`ensures`, step `requires`, `ensures` and
  `invariant`) keep their meaning and record-only enforcement. The new
  entity is the business rule; both share the subject key format and the
  `{Module, :fun}` reference shape.
- **First users:** billing's credit grants replace the hand-written guard
  where the declaration covers it; RESHER declares its register rules.

## Non-Goals

- Changing `verification/FR-004` or `FR-005`: a contract stays record-only
  in production.
- A temporal logic. Two quantifiers only: the current rows, and every
  position through a product `scan` module.
- Rules across two resources (a debit equal to a credit, a reservation
  under a balance). A product writes them as a `scan` until a second
  consumer needs a declaration.
- Database `CHECK` constraints. They cannot follow a tenant's setting and
  give a person no message; `ash_postgres` already offers them where a rule
  always holds.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-127` (a declared invariant is checked in
  the writing transaction), `platform/FR-128` (enforcement per tenant and
  the issue sink) and `platform/FR-219` (reconciliation).
- `testing`: adds `testing/FR-1050` (a derived property test per invariant).

## Impact

`lagrange_resource` gains a section, a transformer adding an after-action
change, a verifier, an issue sink behaviour and a sweep worker. The test
kit gains a derived suite. Billing's `CreditPacks.draw/4` can drop its
balance re-check once the declaration holds it. Products that declare
nothing are unchanged.

## Consumers

- billing: `packages/lagrange_billing/lib/lagrange/billing/credit_packs.ex` guards a grant's balance and the drawn-or-billed rule by hand with an advisory lock and no generated test.
- RESHER: every register (stock, settlements, cash) declares a never-negative or totals-equal-movements rule, refused or reported by the tenant's setting.

Cost: one DSL section with one entity, one change, one behaviour, one sweep worker and one derived suite.
Escape hatch: a product leaves a rule undeclared and writes its own change or validation, as billing does today.
