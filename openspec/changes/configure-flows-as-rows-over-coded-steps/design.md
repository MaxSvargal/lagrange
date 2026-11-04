## Context

See proposal.md, Why. Facts that shape the design:

- ADR 0007, decision 1: order, gates and boundaries are code; what they run
  with is versioned rows with a shipped default in code. Its rejected
  alternative is a graph stored as data.
- `Lagrange.Engine.Profiles.resolve/2` is pure and merges operator layers
  over code defaults. Its fields are model knobs.
- `ModelAccess.Tier` is a versioned row whose rollback publishes an old
  version again.
- A run already stores `input` and `scope_snapshot` at admission, read by
  every step.

## Goals / Non-Goals

Goals: a company fills a coded process's parameters through a screen, a
bad value never reaches a run, and a running process never changes under a
person. Non-goals beyond the proposal: no settings UI in the platform; the
product draws it from the schema.

## Decisions

### D1. Choices among coded variants, not edges as data

A choice names values, and a `branch` step with `on: <choice>` maps each
value to a step the flow declares, beside the existing `when:` arms
(`flow/dsl/extension.ex:148`). The compile-time graph check of the flow is unchanged, which is
the reason ADR 0007 gave for keeping order in code.

Alternatives: a stored graph (rejected by ADR 0007); a free-form map passed
as run input (rejected: each flow re-validates, and nothing pins it).

### D2. A separate tenant resource, not a new profile layer

Profile layers are operator-written and typed as a profile (tier, effort,
turns, tools). Adding a flow-settings field to them would let operators and
tenants write the same row and widen a pure resolver with unrelated types.
A tenant-scoped resource with `multitenancy strategy: :attribute` and the
`Tier` versioning shape keeps the write under the product's policy and the
tenant boundary.

Alternatives: a layer kind `:tenant_flow` in Profiles (rejected: mixed
writers); product-side storage only (that is the incubating path; the
pinning seam still needs the run).

### D3. Pin at admission

The run stores the resolved values and the version beside `input`. Steps
read the run, so no step can observe an edit. A person who needs the new
setting on an old run cancels it and starts again, which is what they see
on screen.

Alternatives: read the row at each step (rejected: an approval route could
change between two approvals); lock the row while runs are open (rejected:
a company could never change a setting with long runs open).

## Reuse record

- `Lagrange.Engine.Profiles`: considered and rejected for storage (D2); its
  idea of a code default under rows is reused.
- `ModelAccess.Tier` versioning: reused as the row shape.
- Spark options schemas (`Spark.Options`): reused for the `settings`
  schema and its validation errors.
- `ash_state_machine`: not a candidate; it holds a record's status.
- `AshPhoenix.Form`: the product uses it to draw the settings form from the
  action.

Enforcement: the verifier rejects branches to undeclared steps at compile
time; the Ash action validates writes against the schema; the run stores
the pin, so the runner never reads the row after admission.

## Risks / Trade-offs

- A choice list grows per tenant request. Each new value is a code change
  with its steps, by design.
- A removed setting key leaves old rows with an unknown key. Reads ignore
  keys the schema no longer declares and the next write drops them.

## Open Questions

- Whose policy writes the row: the product's access model port (proposed
  separately) or a check module the flow names?
- Does a product need a third layer between code and tenant, for example a
  plan's allowed choices?
