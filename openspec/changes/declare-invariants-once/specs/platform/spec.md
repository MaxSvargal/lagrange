## ADDED Requirements

### Requirement: `platform/FR-127` — a declared invariant is checked in the transaction that could break it

After an action an `invariant` lists in `after` succeeds, and before its
transaction commits, the rows of `on` that the action touched SHALL be
read once, filtered to those where `holds` is false. A row the action did
not touch SHALL NOT be read on that path. With no `keys`, the touched row
SHALL be the action's own record. A declaration whose `holds` names a field
`on` does not have, or whose `after` names an action the resource does not
have, SHALL fail compilation naming the invariant and the field or action.

#### Scenario: a refusing invariant rolls the action back {#platform/FR-127/S1}
- **GIVEN** an invariant `never_overdrawn` on a grant resource with `holds expr(credits_left >= 0)`, `after [:draw]` and `enforce :refuse`
- **WHEN** a draw would leave a grant at -5
- **THEN** the action returns an error carrying the invariant's explained text, and no row the action wrote remains

#### Scenario: an untouched broken row does not refuse {#platform/FR-127/S2}
- **GIVEN** a grant already at -5 written before the invariant was declared
- **WHEN** a draw touches only another grant and leaves it at 10
- **THEN** the draw succeeds

#### Scenario: an unknown field does not compile {#platform/FR-127/S3}
- **WHEN** a resource declares an invariant whose `holds` names `credit_left` and `on` has no such field
- **THEN** compilation fails naming the invariant and `credit_left`

### Requirement: `platform/FR-128` — enforcement follows the tenant's setting, and a report reaches the product

`enforce` SHALL resolve, for each check, to `:refuse`, `:report` or `:off`;
a `{Module, :fun}` reference SHALL be called with the tenant and the
invariant. Under `:report` the action SHALL commit unchanged, and after the
commit one issue per broken row SHALL be handed to the product's issue sink
module, naming the invariant, the row's key, the values `holds` read, the
action and the actor. Under `:off` nothing SHALL be read. A rolled-back
action SHALL hand nothing to the sink. A product with a reporting
invariant and no sink module SHALL fail its boot check naming the
invariant.

#### Scenario: a tenant that accepts the shortfall gets an issue {#platform/FR-128/S1}
- **GIVEN** an invariant whose `enforce` callback answers `:report` for tenant A and `:refuse` for tenant B
- **WHEN** the same breaking draw runs in each tenant
- **THEN** tenant A's draw commits and the sink receives one issue naming the row; tenant B's draw is refused and the sink receives nothing

#### Scenario: a reporting invariant without a sink stops the boot {#platform/FR-128/S2}
- **WHEN** a product declares a reporting invariant and configures no sink
- **THEN** the boot stops naming the invariant

### Requirement: `platform/FR-219` — a reconciliation finds what the transaction missed

A reconciliation sweep SHALL read, per tenant, every row of `on` for each
declared invariant that is not `:off` for that tenant, and every position
its `scan` module reports, and hand each broken row to the issue sink. Two
runs over unchanged data SHALL hand the sink the same issues, each keyed by
invariant and row, so the sink can keep one open issue per key. The sweep
SHALL run on the platform sweeps queue.

#### Scenario: a row broken outside the action path is found {#platform/FR-219/S1}
- **GIVEN** a grant set to -5 by a direct write that bypassed the action
- **WHEN** the reconciliation runs for that tenant
- **THEN** the sink receives one issue naming the grant, and a second run hands the same key again
