## Context

See proposal.md, Why. Facts that shape the design, checked against the
code on 2026-11-05:

- ADR 0007, decision 1
  (`openspec/adr/0007-the-agent-platform-is-configured-data-over-a-coded-engine.md`):
  order, gates and boundaries are code; what they run with is versioned rows with a shipped
  default in code. Its rejected alternative is a graph stored as data.
- `Lagrange.Engine.Profiles.resolve/2` (`profiles.ex:59`) is pure and
  merges operator layers over code defaults
  (`@operator_scopes [:global, :plan, :tenant, :route, :arm]`). Its fields
  are model knobs.
- `ModelAccess.Tier` is a versioned row: `publish` runs
  `Profiles.Changes.Version` (version one above the newest row with the
  same key, read in the write's transaction; a unique identity refuses a
  concurrent twin), and `current` and `history` reads. The change lives in
  `lagrange_engine` and says it serves "any row of the same shape".
- A run already stores `input` and `scope_snapshot` at admission. A step
  body gets `Flow.Context` (`flow/context.ex`: run, step, attempt, item,
  scope, now, started_at), built by `context/3` in `flow/runner.ex`; it has
  no settings.
- The `branch` entity (`flow/dsl/extension.ex:149`) requires `when:` and
  `else:`; the runner picks the arm at `flow/runner.ex:643`. Steps resolve
  at compile time in `Flow.Dsl.Verifiers.StepsResolve`.
- Every flow run, a child's included, is created through `Run`'s
  `:admit_flow`, whose changes settle the flow, pipeline, route and budget.

## Goals / Non-Goals

Goals: a company fills a coded process's parameters through a screen, a
bad value never reaches a run, and a running process never changes under a
person. Non-goals beyond the proposal: no settings UI in the platform; the
product draws it from the schema.

## Decisions

### D1. Choices among coded variants, not edges as data

A `settings` section on the flow declares `setting :threshold, :decimal,
default: 0` and `choice :route, [:single, :two_level], default: :single`.
A key's type is an Ash type, so a decimal casts to `Decimal` and a write
error reads as an Ash field error. A variant is picked by the `branch`
step the engine already has: `when: [approve_first: {Route, :two_level?}]`,
`else: :approve`, where the function reads `settings` from the context it
is given (`flow/dsl/extension.ex:149-160`, `flow/runner.ex:640-645`).
`StepsResolve` already checks that every arm names a declared step. A
`Check` error names the flow and the choice when a choice has no default. The compile-time
graph check is unchanged, which is the reason ADR 0007 gave for keeping
order in code.

Alternatives: a stored graph (rejected by ADR 0007); a free-form map passed
as run input (rejected: each flow re-validates, and nothing pins it).

### D2. A separate tenant resource, not a new profile layer

Profile layers are operator-written and typed as a profile (tier, effort,
turns, tools). Adding a flow-settings field to them would let operators and
tenants write the same row and widen a pure resolver with unrelated types.
A new resource, `Lagrange.Engine.FlowSettings` in `Lagrange.Engine`, has
`multitenancy strategy: :attribute, attribute: :tenant_id` and the `Tier`
shape: `flow` (the pipeline name), `values` (a map), `version`,
`author_id`; a `:write` create running `Profiles.Changes.Version` keyed on
`flow`; `:current` and `:history` reads; and a unique identity on
`(tenant_id, flow, version)`. `:write` validates `values` against the
flow's schema and answers one error per key for an unknown key, a wrong
type or a value outside a choice. A refused write inserts nothing, so the
previous version stays current.

Alternatives: a layer kind `:tenant_flow` in Profiles (rejected: mixed
writers); product-side storage only (that is the incubating path; the
pinning seam still needs the run).

### D3. Pin at admission

A change on `:admit_flow`, beside the existing settle changes, resolves
`code default < tenant row` for the run's flow and writes two attributes
on the run: `settings` (a map) and `settings_version` (the row version, or
`nil` when only code defaults apply). The proposal's "one field on the
run" is these two. The values come from the change, not from the caller,
so a caller cannot pass a setting the row does not hold. A child run is
admitted through the same action and pins its own flow's settings.
`Flow.Context` gains `settings`, filled from the run, so no step can
observe an edit; a branch's `when:` function reads it. `Flow.status/2` from
`split-the-flow-runtime-from-agent-words` returns both attributes. A
person who needs the new setting on an old run cancels it and starts
again, which is what they see on screen.

Alternatives: read the row at each step (rejected: an approval route could
change between two approvals); lock the row while runs are open (rejected:
a company could never change a setting with long runs open).

### D4. The flow names the write policy

`FlowSettings` cannot know a product's roles, and the access-model port is
a separate draft. The `settings` section takes `policy: Module`, an
`Ash.Policy.SimpleCheck` the `:write` and the reads authorize through; a
flow that names none can be read by its tenant and written by no one but
an operator. When the access-model port lands, a product passes its
port's check here; nothing in this resource changes.

## Reuse record

- `Lagrange.Engine.Profiles`: considered and rejected for storage (D2); its
  idea of a code default under rows is reused.
- `Profiles.Changes.Version` and the `ModelAccess.Tier` shape: reused for
  `FlowSettings`.
- Ash types (`Ash.Type.cast_input/3`): reused to type and cast settings.
  The first draft named `Spark.Options`, which has no decimal type and
  answers errors outside Ash's field errors.
- `ash_state_machine`: not a candidate; it holds a record's status.
- `AshPhoenix.Form`: the product uses it to draw the settings form from the
  action.

Enforcement: the verifier rejects branches to undeclared steps at compile
time; the Ash action validates writes against the schema; the run stores
the pin, so the runner never reads the row after admission.

## Deferred

By the owner's simplification review (2026-11-05):

- **Cut: `branch on: <choice>, to: [value: step]`** (was
  `engine/FR-552/S3` and task 1.2). `when: [step: {m, f}]` already picks
  an arm with a function given the run's state and context
  (`flow/runner.ex:640-645`), and the context gains `settings` here. A
  `to:` map would only add a check that every value of a choice is
  mapped. Build it if a product ships a flow whose choice gained a value
  no arm handles.

## Risks / Trade-offs

- A choice list grows per tenant request. Each new value is a code change
  with its steps, by design.
- A removed setting key leaves old rows with an unknown key. Reads ignore
  keys the schema no longer declares and the next write drops them.
- A decimal pinned on the run is stored in JSON as a string. The runner
  casts the pinned map through the schema when it builds the context, so
  a step reads a `Decimal`.

## Open Questions

Settled here:

- Whose policy writes the row: the check module the flow names (D4). The
  product's access-model port plugs in as that check when it lands.
- A third layer between code and tenant (a plan's allowed choices): not
  now. Nothing in RESHER needs it, and adding one later is one more
  operand in the resolve, not a new resource.

## Settled while building

- `Profiles.Changes.Version` read the newest version with no tenant, so on
  a multitenant row its numbering query raised `TenantRequired`. It now
  reads under the write's tenant; rows with no multitenancy (`Tier`,
  `PlanCap`, `Layer`, `GoldenSet`) read as before. Task 2.2's oracle
  ("keying on `flow` without the tenant") is therefore injected as the
  numbering query bypassing multitenancy, which is the same fault.
- A write for a flow that is not registered is refused by the flow's
  policy check (it has no policy to ask), before its values are checked.
- `FlowSettings.flow` is the flow's registered name, the run's `pipeline`;
  a write naming the module is stored under the name.
- `Flow.Context.settings` landed with task 3.1, not 3.2: S1's branch reads
  the run's route from its context, so pinning could not be verified
  without it. The runner loads it from the run's pinned map through the
  flow's schema (`Flow.Settings.load/2`), so a decimal reaches the step as
  a `Decimal`. Task 3.2 keeps `Flow.status/2`.
- `PinSettings` runs before the action, in the admission's transaction, and
  reads the row with authorization off: the tenant's own row, which the
  admitting caller need not be allowed to read.

- The `settings` section with its `setting` and `choice` entities and its
  `policy` option brings three option names the engine's DSLs had not
  used, so `packages/lagrange_engine/options.ceiling` rises from 102 to
  105.
