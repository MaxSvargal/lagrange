## Context

See proposal.md, Why. The facts that shape the design, checked against the
code on 2026-11-05:

- `merge-the-flow-dsls` made `Lagrange.Engine.Flow` the single entry point
  and kept the `pipeline` section and its option names as a Non-Goal.
  This change must keep that. `flow.ex` uses `Spark.Dsl` with four
  extensions: `Pipeline.Dsl.Extension`, `Flow.Dsl.Extension`,
  `Executors.Model.Dsl` (the `model` section) and `Flow.Observability`.
- The pipeline identity options default for an agent pipeline:
  `conversation: true` and `capacity: [holds_tenant_slot?: true]`
  (`pipeline/dsl/extension.ex:428-452`). The default is not cosmetic:
  `Validations.RunHome` refuses `:admit_flow` for a pipeline whose
  `conversation?` is true ("the X pipeline is not a flow"), so today a
  model-free flow that forgets `conversation(false)` cannot start through
  `Flow.Runner.start/3` at all.
- A missing `pipeline_name` raises in the host's registry compile
  (`registry.ex:70`), and two pipelines with one name raise there too
  (`registry.ex:74-77`) without naming the modules.
- The run stores agent words (`run.ex` `current_stage` and
  `starting_stage`, typed `Lagrange.Engine.Role`), and the runner enqueues
  `"role" => to_string(step)` (`flow/runner.ex:80`). The feed reads the
  `"role"` of `:stage_started` (`feed.ex:94`).
- A flow already has the process primitives: `ask`, `wait on:
  {:signal, name}` (the option is `on:`; the moduledoc of
  `flow/signals.ex` says `for:` and is fixed here), `compensate`,
  `attempts`, typed `next` and child flows.
- Deadlines today: a `wait`'s `deadline` is milliseconds after the wait
  began, and a run past it continues at `on_deadline`. A step's `deadline`
  is milliseconds a submitted job may take; past it the step fails with
  `{:error, :job_timeout}`. Both are stored as a moment on the stage
  (`Stage.deadline_at`, written by `pend` and `submitted/5`).
- There is no run time to live. A run moves to `expired` only from
  `:awaiting_input` (`run/lifecycle.ex`), when the gate it is parked on
  passes its `expires_at` and `Changes.ExpireRunWithGate` expires the run
  in an after-commit hook. A flow `ask:` opens its gate with
  `Gates.open(stage, step.ask, authorize?: false)` (`runner.ex:361`), so
  it takes the default expiry, `Gates.wait_seconds/0` (24 hours).
- `Lagrange.Engine.Flow.Signals.deliver/3` locks the run `FOR UPDATE` in
  `Events.transact`, records a `:signal_received` run event with the name
  in `payload["name"]`, and enqueues a check when the run waits. The
  event's `seq` comes from a `RunCursor` upsert in
  `Changes.EmitRunEvent`, which keeps it gapless, so it is allocated
  before the insert.
- `Lagrange.Engine.Run` has `tenant_isolation isolated?(true)` and no Ash
  multitenancy block; `Lagrange.Engine.Gate` has
  `multitenancy strategy: :attribute, global?: true`.
- `Ash.Signals` ships in the locked Ash (3.37.2). The durable delivery a
  product listens with is the kernel's, added by
  `route-effects-by-commit-point` (`platform/FR-121`).

## Goals / Non-Goals

Goals: a process author writes no agent option and reads no agent word.
Non-goals beyond the proposal: no new runner, no change to the model
executor, no column rename.

## Decisions

### D1. Defaults follow the declared executors, at compile time

A transformer in `Flow.Dsl.Extension` reads the flow's steps after
`BuildSteps`. With no `:model` executor and no `model` section it sets
`conversation: false` and `capacity: [holds_tenant_slot?: false]` where the
author wrote nothing, and sets `pipeline_name` to the underscored last
segment of the module. It writes the options into the DSL state, so
`Pipelines.name/1`, `Pipelines.conversation?/1` and the admission's
`holds_tenant_slot?` read them unchanged. The duplicate check stays in the
host's registry compile, which is where every flow is known, and its
message names both modules.

Alternatives:
- A second DSL (`use Lagrange.Engine.Process`). Rejected: it reverses
  `merge-the-flow-dsls` and splits the conformance and example kits.
- Change the defaults for every flow. Rejected: every agent pipeline in
  Axonn would need explicit options, and a missing one silently drops a
  conversation.

### D2. Rename on the read side only

`Flow.status(run_id, scope)` and the event payloads speak `step`. Storage,
Ash attributes and the pipeline registry keep `stage` and `role`. A rename
of `current_stage` touches a migration, the admin matrix and every
product's queries; it is a later change with its own plan. Payloads carry
`step`, `stage` and `role` for one release so a subscriber can move. The
job args keep `"role"`; they are not a payload a product reads.

Alternatives: rename columns now (rejected: blast radius far beyond the
gain); keep agent words and document them (rejected: every process product
pays the translation).

### D3. The subject is a reference, not a relationship

A run stores `subject_resource` and `subject_id` as strings, with an index
on `(tenant_id, subject_resource, subject_id)`. `:admit_flow` gains a
`subject` argument; `Flow.Runner.start/3` passes it from `opts[:subject]`.
The engine does not declare a relationship to it: a product's resource
lives in a domain the engine cannot name. A change on `:admit_flow` reads
the record once with `Ash.get(resource, id, scope: scope)`, and a record
the caller cannot read (another tenant's, or a missing one) refuses
admission with a reason naming the subject. A product that needs one
active run per subject says so in its own action; the engine does not add
a uniqueness rule. `runs_for/2` reads through a `Run` read action filtered
by the subject and sorted newest first, under the run's existing policies.

### D4. A deadline function answers a moment once

`deadline` on a `wait` and on a step accepts `{module, function}` besides
a positive integer. The runner calls it as `(state, context)` when the
wait or the step begins and stores the answer in `Stage.deadline_at`,
which already holds a moment, so no column is added. The clock compares
stored moments, so a restart does not call the function again. An answer
that is not a `DateTime` fails the step with
`{:deadline_not_a_moment, {module, function}}`. Past the moment, a wait
continues at `on_deadline` and a submitted step fails with
`:job_timeout`, each as it does past a deadline in milliseconds; the
requirement's "continue at `on_deadline`" applies to a wait, and the
scenarios grade a wait. A product whose deadline moves (a company changed
its calendar) signals the run and lets it begin the wait again.

### D5. Run ends emit signals; engine events stay for engine views

A new signal module, `Lagrange.Engine.Signals` (`use Ash.Signals`),
declares `run_completed`, `run_failed`, `run_cancelled` and
`run_expired`, each with `run_id`, `pipeline`, `step`,
`subject_resource`, `subject_id`, `outcome` and `tenant_id`. The `Run`
updates that reach `completed` (`complete`), `failed` (`fail` and
`strand`), `cancelled` (`cancel` and `reroute`) and `expired` (`expire`)
declare `emit` in the after-action phase, so the signal is part of the
action's transaction. The run's tenant is passed explicitly, because `Run`
has no Ash multitenancy to carry it. The expiry that follows a gate's
expiry runs the run's `expire` action in its own transaction after the
gate's commit; the signal is emitted by that action, not by the
after-commit hook, so a crash after the move does not lose it. No second
event path is added. A product then keeps one inbox for its records'
waits without a polling job, and `mix lagrange.signals`
(`platform/FR-122`) lists its listener.

Alternatives: a product subscribes to engine PubSub (rejected:
`platform/FR-120`); a product polls runs by subject (rejected: a fallback
only, with a minute's delay and a query per tick).

## Reuse record

- `Lagrange.Engine.Flow` and its Spark extensions: reused; one transformer
  added.
- `Lagrange.Engine.Flow.Info`: reused for the step list the transformer
  reads.
- `Stage.deadline_at` and the runner's deadline clock: reused for D4.
- `Ash.Signals` and the kernel's durable delivery: reused for D5; no
  engine delivery.
- `Reactor` (installed with Ash): reused as is for one-call operations; no
  wrapper.
- `ash_state_machine`: not a candidate; it holds a record's status, not a
  process that waits.
- Oban workflows: rejected; the engine already owns durable steps,
  compensation and asks.

Enforcement: the transformer runs at compile time; the rest is tested
per scenario.

## Scenario wording fixed

`engine/FR-559/S2` said "a run whose global time to live passes while it
waits". The engine has no run time to live, so that GIVEN cannot be set
up. It now reads "a run parked on an ask whose gate's expiry passes",
which is the only path to `expired`. The requirement and its id are
unchanged.

## Risks / Trade-offs

- A flow that later gains a model step silently gains a conversation. The
  scenario in `engine/FR-562` S2 pins it.
- Two keys on payloads for one release. The removal is written in the
  engine `CHANGELOG.md` with the release that drops it.
- `engine/FR-559/S1` needs the durable delivery, so this change lands
  after `route-effects-by-commit-point`. The metadata says so. The test
  declares its listener in a test fixture, because the engine reaches the
  kernel only in test.

## Deferred

By the owner's simplification review (2026-11-05):

- **Cut: the Reactor and Flow boundary warning** (was `engine/FR-551`,
  its `reactor_boundary` silencer and `mix lagrange.flows`). A product
  states its own rule, as RESHER does ("a multi-domain operation is a
  Reactor"). Build a check if a second product's review keeps arguing
  the same case.
- **Cut: gate signals** (`gate_opened` to `gate_cancelled`, was in
  `engine/FR-559`, with S3). No product listens to them: RESHER keeps a
  person's decision on its record. Build them when a product listens to
  a gate.
- **Cut: a signal delivered once per key** (was `engine/FR-560`). A
  product's relay that runs as a durable listener already takes effect
  once through the receipt of `route-effects-by-commit-point`
  (`platform/FR-121`). A relay outside a listener, such as a webhook
  retried by its sender, is not covered; build the key when a product
  has one.

## Open Questions

Settled here:

- `status/2` does not return step labels. A screen reads them from
  `Flow.Info`; the status stays the run's state.
- `stage` and `role` leave payloads in the first minor release after this
  change lands; the `CHANGELOG.md` entry names it.
- A gate names no assignee and its policy is `gates:write` for the tenant.
  An assignee and a per-ask expiry are a later change. Until then an ask
  expires with the default gate expiry, and a product that needs a
  person's decision with its own deadline keeps it on its record.
- A failed run stays terminal. A process product admits a new run with
  the same subject, and `runs_for/2` lists both.

Settled while building:

- The step on every flow-run event is set once, on `RunEvent :emit`
  (`RunEvent.Changes.FlowWords`), rather than in each of the four
  emitters. A terminal event of a completed run, whose current step is
  cleared, names the step the run ended on: its failed step, else its
  last stage. `ReadParent` keeps `origin`, `current_stage` and
  `failed_stage` on the run it reads, so an event still reads its run
  once (`tenancy/FR-017`).
- The subject is read as the caller with the caller's tenant context and
  the caller's `authorize?`. A server caller that admits with
  `authorize?: false` reads it so too. A module that is not an Ash
  resource, a missing record and a refused read all refuse admission with
  the same message, `cannot be read in this scope: <Resource> <id>`, so a
  caller cannot tell another tenant's record from no record.
- A step's function deadline is asked when the step begins, before its
  body runs, so a wrong answer fails the step before any side effect; a
  synchronous step asks it too, though only a submitted job uses it. The
  test fixture holds the tenant's zone as the fixed offset +04:00: the
  engine ships no time zone database.
- A run's end signal is emitted dynamically by one change on each ending
  action, because `emit`'s static form takes the tenant from the
  changeset and cannot name the step a `complete` has just cleared. The
  step is the failed step, else the step the run was on before the move.
  An emit that fails, an inline listener's failure among them, fails the
  move: the end and what the product does with it commit together or not
  at all. On the gate-expiry path that leaves the run parked and logged,
  as any other failed run expiry is.
- The engine's test listener on `run_completed` is durable, so every
  engine test whose run completes enqueues one `effects` job that nothing
  drains; the test kit drains only the engine's own queues.
