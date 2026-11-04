## Why

`Lagrange.Engine.Flow` is the one entry point for a long process
(`packages/lagrange_engine/lib/lagrange/engine/flow.ex:1-17`), and the
archived `merge-the-flow-dsls` change kept it that way. Its defaults still
assume a model conversation:

- A flow with no model step must switch the agent parts off by hand. Axonn's
  `apps/axonn/lib/axonn/design/reference_capture.ex:85-87` declares
  `pipeline_name`, `conversation(false)` and
  `capacity(holds_tenant_slot?: false)` to fetch one page.
  `conversation` defaults to `true` and `holds_tenant_slot?` to `true`
  (`packages/lagrange_engine/lib/lagrange/engine/pipeline/dsl/extension.ex:435-452`).
- The words a person and a log read are the agent's words. A step "is its
  role in the run's records" (`flow/dsl/extension.ex:4`), the job carries
  `"role"` (`flow/runner.ex:80`), and the run stores `current_stage`
  (`run.ex:255`). A process author writes `step` and reads `stage` and
  `role` back.

A process product pays for agent defaults it does not use and learns two
vocabularies for one thing.

## What Changes

- **Process defaults.** A flow that declares no step with the `:model`
  executor and no `model` section runs with no conversation, takes no
  tenant model slot, and takes its pipeline name from the module when it
  declares none. A flow with a model step keeps today's defaults. An
  explicit option still wins.
- **Flow words on the read side.** `Lagrange.Engine.Flow.status/2`
  returns a run the caller's scope can read, in flow words: the current `step`, the steps done, open
  `asks`, and the outcome. Events and PubSub payloads a flow publishes carry
  `step`, with `stage` and `role` kept beside it for one release.
  Storage keeps its columns; a later change may rename them.
- **A run names its subject.** Admission takes an optional `subject`, a
  resource and a primary key the caller's scope can read. The run stores it,
  `Lagrange.Engine.Flow.runs_for/2` lists the runs of one subject, and the
  run's events carry it. A product's record that waits for a run finds it
  without reading run input.
- **A wait's deadline can be a moment.** A `wait` and a step's `deadline`
  accept `{module, function}` that answers a `DateTime` from the run's state,
  besides milliseconds. A deadline such as "the 25th of the month" or "two
  working days" is then the product's function, not a guess in milliseconds.
- **A run's end is a signal.** A run completed, failed, cancelled or
  expired emits an `Ash.Signals` signal in the transition's transaction
  with the run, its pipeline, its step, its subject and its tenant. A product
  listens with the durable delivery of `route-effects-by-commit-point`
  (`platform/FR-121`): it moves the record a run was started for, without
  subscribing to engine PubSub or polling.

## Non-Goals

- Undoing `merge-the-flow-dsls`. There is still one DSL and one runner.
- Renaming storage columns (`current_stage`, `starting_stage`,
  `failed_stage`) or the `pipeline` section. Both need a migration plan of
  their own.
- Changing the agent defaults for a flow with a model step.
- Wrapping `Reactor` in a Lagrange DSL, or checking when a flow should
  be one. Products use Reactor as is; the owner's simplification review
  (2026-11-05) cut the boundary warning, the gate signals and the
  per-key signal delivery (design, Deferred).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: adds `engine/FR-562` (process defaults), `engine/FR-563` (flow
  words on the read side), `engine/FR-557` (a run names its subject),
  `engine/FR-558` (a deadline can be a moment) and `engine/FR-559` (run
  transitions emit signals).

## Impact

`lagrange_engine`: a transformer that fills the process defaults, a read
function on `Lagrange.Engine.Flow`, an added key on flow events, a
deadline option that accepts a function, and signals on the run
transitions. One migration: the `subject_resource` and `subject_id`
columns and their index on runs.
Axonn's model-free flows can drop three lines each.

Depends on `route-effects-by-commit-point` for the durable delivery that
`engine/FR-559` listeners use.

## Consumers

- Axonn: `apps/axonn/lib/axonn/design/reference_capture.ex` switches off the conversation and the tenant slot by hand for a flow with one fetching step.
- RESHER: month closing, the exchange with an accounting system and imports in parts are model-free flows, each with a subject (the period, the exchange node, the import), and each moves its record when it ends (`engine/FR-559`). Approvals, signing and documents that wait for a receipt stay states of their records with timers from AshOban (RESHER OPEN-347, variant D); RESHER flows declare no `ask`, because a person's decision lives on the record. Posting stays a Reactor under RESHER's own rule.

Cost: one transformer, two read functions, one event key, one migration, one option type, signals on the run's end transitions.
Escape hatch: a flow declares `conversation`, `capacity` or `pipeline_name` explicitly and gets exactly what it declares.
