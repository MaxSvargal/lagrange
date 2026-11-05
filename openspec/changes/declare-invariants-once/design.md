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

The change answers `atomic/3` with itself, as `Ensure.Change` does: a
listed action may be atomic (billing's `CreditGrant` `:draw` is an
`atomic_update`), and an after-action hook runs on both paths. The
transformer runs after `Ash.Resource.Transformers.SetPrimaryActions`, the
order `AddEnsures` already uses.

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

### D6. Where each part lives (grounded 2026-11-05)

The proposal puts everything in `lagrange_resource`. The code says
otherwise for two parts:

- `lagrange_resource` is a `library` package with no Oban dependency, and
  the queue the archived `give-platform-sweeps-their-own-queue` created is
  named `:maintenance`, declared by `Lagrange.Platform.Kernel.queues/0` in
  `lagrange_kernel`. So reconciliation is split: a plain function in
  `lagrange_resource` reconciles one resource for one tenant, and an Oban
  worker in `lagrange_kernel` runs it per tenant on `:maintenance`,
  scheduled by a row in `Lagrange.Platform.Kernel.crontab/0`.
- Boot checks a product fails on live in `Lagrange.Platform.Application`
  (`lagrange_kernel`), whose `diagnose/0` already reads
  `Lagrange.Config.ash_domains()`. The missing-sink check of
  `platform/FR-128` is one more entry there.

The DSL section, transformer, change, verifier, reconciliation function and
sink behaviour stay in `lagrange_resource`.

### D7. The sink is configured like the recorder

`Lagrange.Resource.Invariants.Sink` is a one-callback behaviour named by
`config :lagrange_resource, Lagrange.Resource.Invariants, sink:` and read
through `Lagrange.Config.get_env/3`, the way `Lagrange.Verification.Runtime`
reads its `recorder:`. The package rule (Application env only in a Config
module) holds because `Lagrange.Config` is that module.

### D8. The derived kit sits beside the transitions kit

`Lagrange.Resource.Test.Invariants` goes in `lagrange_resource`'s test
support next to `Lagrange.Resource.Test.Transitions`.
`ship-conformance-kits-with-dsl-packages` moves the transitions kit to
`test_kit/`, a product-reachable home; this kit goes beside it there. `testing/FR-1050/S1` observes
"deleting the change makes it fail" without a mutant: its test declares a
fixture resource whose extension list adds a test-only transformer, run
after the invariants transformer, that removes the attached change, and
asserts the kit's run fails naming the invariant. No scenario wording
changes.

### D9. Billing does not adopt the declaration here

The proposal says billing keeps "a grant never goes below zero" by hand
with the advisory lock. The code differs: `CreditGrant` already holds
`credits_left >= 0` as an `ash_postgres` check constraint
(`credits_left_within_credits`) and a `compare` validation on `:draw`, and
`Lagrange.AdvisoryLock` in `CreditPacks.draw/4` serialises the settlement
of `CreditDraw.accounted_credits`, not a balance. The drawn-or-billed rule
spans `CreditDraw` and `CreditGrant`, a two-resource rule the proposal's
non-goals leave to a `scan`. So nothing in billing is replaced in this
change, the proposal's Impact line about dropping a re-check does not
hold, and billing adopts the declaration in its own change if it wants
`:report` or reconciliation for a grant. The scenarios run on a
grant-shaped fixture resource in `lagrange_resource`'s tests, on its
`TestRepo`.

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
- `Lagrange.AdvisoryLock` (`lagrange_kernel`, called by billing at
  `credit_packs.ex:268`): stays the way to serialise writers; the invariant
  checks, it does not lock.
- The `:maintenance` queue (`give-platform-sweeps-their-own-queue`,
  archived; `Lagrange.Platform.Kernel.queues/0`): reused for
  reconciliation, with a row in the same module's `crontab/0`.
- `Lagrange.Platform.Application.diagnose/0`: reused for the missing-sink
  boot check.
- `Lagrange.Resource.Test.Compile`: reused to assert the verifier's compile
  error in a test.
- Ash validations, `ash_postgres` `check_constraints`, `ash_state_machine`:
  examined; each sees one changeset or always holds, so none replaces this.
- `stream_data`: the generator for the derived test.

## Risks / Trade-offs

- [A wrong `keys` callback hides a break] → the derived test of
  `testing/FR-1050` compares it with a full scan on every run, and
  reconciliation catches the rest in production.
- [Reconciliation cost on large tenants] → a `scan` is the product's code
  and can use windows; the sweep's duration is measured before a schedule
  is chosen (`docs/agents/measurements.md`).
- [Report floods the sink] → one issue per invariant and row key; the sink
  decides how to group them.

## Deferred

The whole draft, by the owner's simplification review (2026-11-05). The
only platform consumer, billing, does not adopt the declaration (D9), and
its grant rule already holds as a check constraint
(`lagrange_billing/lib/lagrange/billing/credit_grant.ex:20-24`). Build it
when a product, RESHER's registers first, declares a rule it cannot keep
in one constraint.

## Open Questions

- Should the issue sink be a platform resource tenants read through a
  shared component, or stay a product port until a second product shows
  issues to tenants? This draft keeps it a port.
- Resolved: billing adopts the declaration in its own change, if at all
  (D9).
