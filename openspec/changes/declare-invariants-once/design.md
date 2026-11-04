## Context

See proposal.md, Why. Two facts shape the design:

- `Lagrange.Verification.Runtime` is record-only in production by
  requirement (`verification/FR-005`), and its violations are operator
  telemetry. Business rules need the opposite: a person-facing message, a
  tenant's choice, and sometimes a refusal.
- Ash gives one-changeset validations, policies, `ash_state_machine`
  transitions and `ash_postgres` check constraints. None reads other rows
  after the write, follows a tenant setting, or reconciles later.

## Goals / Non-Goals

Goals: one declaration produces the in-transaction check, the report path,
the reconciliation and a property test. Non-goals beyond the proposal: no
query planner of our own; the keyed read is one Ash read with a filter.

## Decisions

### D1. A separate entity, not a widened `ensures`

`ensures` is a contract on one result, graded by examples
(`verification/FR-002`, `FR-004`). An invariant is a rule over rows that
must keep holding. Mixing them would make `FR-005` conditional. Shared:
the subject key format (`<Resource>.<invariant>`), the `{Module, :fun}`
reference shape, and `Runtime.name/2` for naming.

Alternatives: a mode flag on `ensures` (rejected: one entity with two
enforcement semantics); flow-style step invariants on resources (rejected:
they see one state, not rows).

### D2. Touched keys are declared, not inferred

`keys` is a `{Module, :fun}` from the action's result and changeset to the
`on` rows' keys; without it the action's own record is the row. Inferring
monotonicity from `holds` (only a decrease can break `x >= 0`) is a product
optimisation: a product's `keys` callback may return only the keys whose
delta made things worse. RESHER's plan needs exactly that so that enabling
a control does not refuse documents that did not worsen an old shortfall.

Alternative: read every row of `on` after every action (rejected: cost
grows with the tenant, not with the write).

### D3. `:refuse` is an Ash error from an after-action change

The transformer adds one change to each `after` action that runs inside the
transaction; a broken row under `:refuse` returns an
`Ash.Error.Invalid` carrying the explained text, and Ash rolls back. Under
`:report` the change collects issues and hands them over in
`after_transaction`, the way `Lagrange.Resource.Verification.Ensure` defers
a recorded violation past a rollback.

### D4. Positions over time are a `scan` module

"Never negative at any position" depends on ordering, windows and history
the platform does not know. A `scan` module implements one callback,
`violations(invariant, tenant, keys)`, and the platform calls it from the
transaction path (with the touched keys) and from reconciliation (with
`:all`). The derived property test compares the scan with a fold of the
generated history, so the product's fast scan has an oracle.

### D5. Enforcement is code, settings are values

Principle XIII.5: decisions are code. `enforce` is an atom or a
`{Module, :fun}` the product writes; it reads the tenant's setting (a
value) and answers an atom. The platform never interprets a stored rule.

## Reuse record

- `Lagrange.Verification.Runtime` and `Lagrange.Verification.Violation`
  (`lagrange_resource`, `lagrange_kernel`): reused for naming and subject
  keys; not reused for enforcement or storage (operator-only by
  `verification/FR-005`).
- `Lagrange.Resource.Verification.Ensure`: its `defer` path is the model
  for handing a report over after the transaction.
- `Lagrange.Resource.Changes.RequireState` and the transitions kit
  (`testing/FR-038`): the model for a derived test generated from a
  declaration.
- `Lagrange.AdvisoryLock` (billing `credit_packs.ex:268`): stays the way to
  serialise writers; the invariant checks, it does not lock.
- The platform sweeps queue (`give-platform-sweeps-their-own-queue`,
  archived): reused for reconciliation.
- Ash validations, `ash_postgres` `check_constraints`, `ash_state_machine`:
  examined; each sees one changeset or always holds, so none replaces this.
- `stream_data`: the generator for the derived test.

## Risks / Trade-offs

- [A wrong `keys` callback hides a break] → the derived test of
  `testing/FR-938` compares it with a full scan on every run, and
  reconciliation catches the rest in production.
- [Reconciliation cost on large tenants] → a `scan` is the product's code
  and can use windows; the sweep's duration is measured before a schedule
  is chosen (`docs/agents/measurements.md`).
- [Report floods the sink] → one issue per invariant and row key; the sink
  decides how to group them.

## Open Questions

- Should the issue sink be a platform resource tenants read through a
  shared component, or stay a product port until a second product shows
  issues to tenants? This draft keeps it a port.
- Does billing adopt the declaration in this change or in its own?
