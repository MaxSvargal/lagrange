## Context

See proposal.md, Why. The facts that shape the design:

- `merge-the-flow-dsls` made `Lagrange.Engine.Flow` the single entry point
  and kept the `pipeline` section and its option names as a Non-Goal.
  This change must keep that.
- The pipeline identity options default for an agent pipeline:
  `conversation: true` and `holds_tenant_slot?: true`
  (`pipeline/dsl/extension.ex:435-452`).
- The run stores agent words (`run.ex:255` `current_stage`, typed
  `Lagrange.Engine.Role`), and the runner enqueues `"role"`
  (`flow/runner.ex:80`). The role, pass and gate vocabularies are read from
  the pipeline registry (`registry.ex`, `vocabulary.ex`).
- A flow already has the process primitives: `ask`, `wait for:
  {:signal, name}` (`flow/signals.ex`), `compensate`, `attempts`, typed
  `next` and child flows.

## Goals / Non-Goals

Goals: a process author writes no agent option and reads no agent word.
Non-goals beyond the proposal: no new runner, no change to the model
executor, no column rename.

## Decisions

### D1. Defaults follow the declared executors, at compile time

A transformer reads the flow's steps. With no `:model` executor and no
`model` section it fills `conversation: false` and
`capacity: [holds_tenant_slot?: false]` where the author wrote nothing, and
derives `pipeline_name` from the module. The rule is visible in
`mix lagrange.flows` and in the moduledoc.

Alternatives:
- A second DSL (`use Lagrange.Engine.Process`). Rejected: it reverses
  `merge-the-flow-dsls` and splits the conformance and example kits.
- Change the defaults for every flow. Rejected: every agent pipeline in
  Axonn would need explicit options, and a missing one silently drops a
  conversation.

### D2. Rename on the read side only

`Flow.status/2` and the event payloads speak `step`. Storage, Ash
attributes and the pipeline registry keep `stage` and `role`. A rename of
`current_stage` touches a migration, the admin matrix and every
product's queries; it is a later change with its own
plan. Payloads carry both keys for one release so a subscriber can move.

Alternatives: rename columns now (rejected: blast radius far beyond the
gain); keep agent words and document them (rejected: every process product
pays the translation).

### D3. The boundary is a warning with an accepted list

The rule: a `Reactor` finishes in one call, compensates on failure and
waits for nothing; a flow outlives a request. The verifier checks the one
shape that is clearly a Reactor: only `pure` or action steps, no `ask`,
no `wait`, no model step, no `branch` step. It warns rather than fails, because a
flow also buys a person-visible run and durable retries, which can be a
fair reason. `reactor_boundary: :accepted` with a reason silences it and
lists the reason.

Alternatives: an error (rejected: blocks fair uses such as a visible
import run); prose only in the guides (rejected: the argument repeats per
case).

### D4. The subject is a reference, not a relationship

A run stores `subject_resource` and `subject_id`, with an index on both and
the tenant. The engine does not load the subject or declare a relationship to
it: a product's resource lives in a domain the engine cannot name. Admission
reads the record once with the caller's scope to refuse a subject the caller
cannot see. A product that needs one active run per subject says so in its own
action; the engine does not add a uniqueness rule.

### D5. A deadline function answers a moment once

The function runs when the wait or the step begins, and the engine stores the
moment it answers. The clock compares stored moments, as it compares
deadlines in milliseconds today, so a restart does not call the function
again. A product whose deadline moves (a company changed its calendar)
signals the run and lets it begin the wait again.

### D6. Transitions emit signals; engine events stay for engine views

Each gate and run action adds an `emit` the way a product resource does, so
a product reads signals and the engine's own run events stay for the
engine's screens. An expiry that runs in an after-commit step emits from
the transaction that moves the run, not from the step, so a crash after the
move does not lose the signal. No second event path is added. A product
then keeps one inbox for its records' waits without a polling job.

Alternatives: a product subscribes to engine PubSub (rejected:
`platform/FR-120`); a product polls runs by subject (rejected: a fallback
only, with a minute's delay and a query per tick).

### D7. The key is on the signal event

A delivered signal is a run event of kind `:signal_received`. A key goes in
its own column with a partial unique index on `(run_id, name, key)` where
the key is not null; `deliver` inserts with that identity and answers
`:duplicate` on a skipped upsert, the way `Lagrange.Outbox.record` does.

## Reuse record

- `Lagrange.Engine.Flow` and its Spark extensions: reused; one transformer
  and one verifier added.
- `Lagrange.Engine.Flow.Info`: reused for the step list the transformer
  and verifier read.
- `Reactor` (installed with Ash): reused as is for one-call operations; no
  wrapper.
- `ash_state_machine`: not a candidate; it holds a record's status, not a
  process that waits.
- Oban workflows: rejected; the engine already owns durable steps,
  compensation and asks.

Enforcement: the transformer and verifier run at compile time; the
boundary warning is a compile warning, and `mix lagrange.flows` lists the
accepted exceptions.

## Risks / Trade-offs

- A flow that later gains a model step silently gains a conversation. The
  compile output and `mix lagrange.flows` show the change; the scenario in
  `engine/FR-549` S2 pins it.
- Two keys on payloads for one release. The removal goes on the
  compatibility list with its date.

## Open Questions

- Should `status/2` also return the step labels a flow declares, so a
  product screen shows them without reading the DSL?
- Which release removes `stage` and `role` from payloads?
- A gate names no assignee: its policy is `gates:write` for the tenant.
  Should a gate carry an assignee and a deadline of its own, so a product
  inbox can list it? Today `ask` has no `expires_at`, the run's global time
  to live (24 hours) ends the whole run, and a run has one open gate. A
  product that needs a person's decision with a deadline keeps it on its
  record until this is settled.
- A failed run is terminal. Is a restart from the failed step in scope for
  a process product, or does a product admit a new run with the same
  subject?
