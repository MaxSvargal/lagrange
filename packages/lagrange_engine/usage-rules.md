# lagrange_engine usage rules

What a product writes against to run on the Lagrange engine: the declarations
and behaviours, and the engine that runs them.

## The DSL

- `use Lagrange.Engine.Flow`, the one entry point. It holds every section:
  a pipeline of roles (model or tool stages, gates a person answers, checks
  between stages), a durable process of steps (`step`, `map`, `wait`,
  `branch` and child `flow`s, each step a module implementing
  `Lagrange.Engine.Flow.Step`), and the optional `observability` section.
- Register the module in `config :lagrange_engine, :pipelines`; the engine runs only
  registered declarations.

## Declare, never infer

- The declaration is checked when it compiles. A stage's `next`, a role's
  module, an artifact's producer, a check's name, a gate's effect, a hook's
  `{module, function}` and arity: each must resolve, or the build fails
  naming it. Fix the declaration; never silence the verifier.
- Every artifact type has one author: one stage's role or one gate.
  Other stages `consumes` it or `proposes` a revision.
- A model option (`subjects`, `grants`, `sections`, ...) is declared in the
  `model` section's `role_options` under its concern (`tools:`,
  `escalation:`, `prompt:`, `watch:`), never flat and never on the role.
- Every role's prompt ends with the shared voice section
  (`Lagrange.Engine.Roles.PromptSections.voice/1`). A product role says how
  it speaks to the person there, never in its own method text.
- A spent verification bound fails the run `:verification_exhausted`.
  Declare `on_bound(:park)` when a person should decide instead: the run
  waits on the engine's `:bound_spent` gate with the last verdict, and
  `:try_again` reruns the step with a fresh bound. Never catch the failure
  and start a new run: it loses the step's session and the verdict.
- What a tenant may set is declared in the flow's `settings` section:
  `setting :threshold, :decimal, default: 0` or
  `choice :route, [:single, :two_level], default: :single`. A variant is a
  coded step a `branch` picks from the choice; never store an edge as data.
- A tenant's values are written with `Lagrange.Engine.write_flow_settings/3`
  under the flow's `settings policy:` check; a flow naming none is written
  by operators only. Never pass settings as run input.
- Hook modules must not read the pipeline at compile time: the verifiers
  load them.
- Never delete a role, stage or artifact type that runs have recorded:
  retire it (`retired_role`, `retired_stage reads_as:`,
  `retired_artifact`) so old runs still read.

## Start and steer a run

Start a process run with `Lagrange.Engine.Flow.start/3` and signal it
with `Lagrange.Engine.Flow.signal/4`. Start a chat run with
`Lagrange.Engine.Port.AgentRuns.start_run/3` and signal one with
`Lagrange.Engine.Port.AgentRuns.signal/4`. Both refuse with a
`Lagrange.Engine.Port.AgentRuns.Refused`: match on its `reason`
(`:run_finished`, `:unregistered_pipeline`, ...), never on the engine's
error shape. Never start a run through `Lagrange.Engine.Run.Request` or the
`Run` start action. Queue a chat run's stage with
`Lagrange.Engine.Port.AgentRuns.enqueue_stage/4` and take a tenant's run
slot with `claim_slot/2` or `occupy_slot/2`; never name
`Lagrange.Engine.Workers.StageWorker` or `Lagrange.Engine.Admission`.

## Read a declaration

`Lagrange.Engine.Pipeline.Info` (`stages/1`, `artifacts/1`, `tools/1`,
`gates/1`, `capacity/1`, ...), `Lagrange.Engine.Flow.Info` and
`Lagrange.Engine.Executors.Model.Info.role_options/2`. Never read Spark's
DSL state directly.

## Read a run

`Lagrange.Engine.Flow.status/2` answers a flow run's state and its steps
under the caller's `scope:`; each step names who acted (`actor_ref`) and,
for an action step, the resource and action it ran (`action_ref`).

Admit a run for a record with `subject: {resource, primary_key}` on
`Lagrange.Engine.Flow.start/3`; the caller's scope must read the
record. `Lagrange.Engine.Flow.runs_for/2` answers that record's runs,
newest first, under the caller's `scope:`, and each event of such a run
carries `subject_resource` and `subject_id`.

React to a run ending with a listener on `Lagrange.Engine.Signals`
(`run_completed`, `run_failed`, `run_cancelled`, `run_expired`) in
`signals_in`, never with an engine PubSub subscription or a poll. The run
emits in the transaction that ends it, under its tenant: deliver with
`{AshOban.Signals, queue: ...}` and a `Lagrange.Outbox.Listener` body for
work after the commit, inline for work that must commit with the end.

## Test fixtures

Build engine rows in a test through `Lagrange.Engine.Test.Generators`
(`Generators.project/1`, `Generators.thread/1`, `Generators.run/1`,
`Generators.stage/1`, `Generators.finished_stage/1`,
`Generators.invocation/1`, `Generators.created_at/2`,
`Generators.run_tool_stage/3`), or name them:
`@tag given: [:run]` brings a tenant, scope, project and thread with it.
`project/1` builds the `:project` given name, so a host package's or the
product's project resource wins. Never chain engine actions in a `setup`.

A package test that needs a pipeline runs `Lagrange.Engine.Test.FixtureProduct`
(pipeline `:fixture`; routes `:report`, `:signing` starting at the signer, and
the parked `:imported`), not one of its own: name
`Lagrange.Engine.Test.FixtureProduct.Pipelines` in
`config :lagrange_engine, Lagrange.Engine, pipelines:` and `given: [:run]`
takes its first route.

A run that stopped (for instance `:continuations_exhausted`) is retried with
`Lagrange.Engine.retry_run/2` (`engine/FR-606`): it resumes from the stage that
stopped and keeps the finished stages and their artifacts. Offer it to the
person instead of starting a new build.

## Sub-rules

- `lagrange_engine:pipelines`: sections, stages, artifacts, gates.
- `lagrange_engine:flows`: steps, waits, maps, compensation.
- `lagrange_engine:checks_and_tools`: `Check`, `Tool`, `Roles.Role`.
- `lagrange_engine:seams`: the product seam behaviours.

<!-- dsl:start: written by `mix gatehouse.dsl_rules --write`; edit the extension's docs -->

## DSL reference

### `Lagrange.Deliverables.Dsl`

`deliverables`: The flows whose artifacts are handed to a person.

`deliverables.flow`: A flow, by its name or its module, and the deliverables it hands over.

`deliverables.flow.deliver`: An artifact type the flow hands to a person, and its file name pattern.

### `Lagrange.Engine.Executors.Model.Dsl`

`model`: The model executor's options, per role.

`model.role_options`: The options the model executor reads for one role's calls.

### `Lagrange.Engine.Flow.Dsl.Extension`

`flow`: The steps of the flow, in run order.

`flow.step`: A step that runs its executor once and records its result.

`flow.map`: One child stage per item of an earlier step's list, joined once.

`flow.map.step`: A step that runs its executor once and records its result.

`flow.wait`: Waits for a condition, a signal or a timer, checked by the engine's clock.

`flow.branch`: Continues at the first arm whose `{module, function}` holds, else at `else`.

`flow.flow`: A child run of another flow on this run's input.

`flow.retire`: A step the flow no longer has; runs recorded at it resume at `resume_at`.

`start_form`: The form a person starts the flow from, in the inputs and choices of a gate.

`start_form.input`: A typed value the gate asks for, cast and constrained by its Ash type.

`start_form.choose`: A pick among options the gate reads from the run.

`settings`: What a tenant may set for the flow, as a versioned row a run pins at admission.

`settings.setting`: A typed key a tenant may set, with its code default.

`settings.choice`: A choice among the flow's coded variants, which a `branch` reads from its context.

`verification`: The laws the flow's steps keep.

```elixir
verification do
  compensates :reserve
end
```

`verification.compensates`: Running the step and its compensation, over a drawn sequence of inputs, leaves the state before it.

```elixir
compensates :reserve, input: {Stock.Generators, :reserve}, over: [Stock]
```

### `Lagrange.Engine.Flow.Observability`

`observability`: The flow's objectives.

`observability.slo`: An objective on the run, or on the step it names.

### `Lagrange.Engine.Pipeline.Dsl.Extension`

`identity`: The name a run records for this pipeline.

`roles`: The roles and passes the stages name.

`roles.role`: A role a stage runs, with the module implementing `Lagrange.Engine.Roles.Role`.

`roles.retired_role`: A role rows recorded before a merge still carry; nothing writes it.

`roles.pass`: A named pass of a role that runs more than once.

`artifacts`: The artifact types the stages and gates name.

`artifacts.artifact`: A type of output a stage or gate produces.

`artifacts.retired_artifact`: A type rows recorded before it was removed still carry; nothing produces it.

`tools`: The tools the stages and the MCP server name, in the order they are listed.

`tools.tool`: A tool a stage runs or a model call is served over MCP.

`checks`: The verdicts the stages name in `preconditions` and `after`.

`checks.check`: A verdict the engine judges, records and routes.

`pipeline`: The stages a run moves through.

`pipeline.stage`: One stage of the pipeline, in run order.

`pipeline.retired_stage`: A stage runs recorded before it was removed still carry, read as `reads_as`.

`routes`: The routes this pipeline owns.

`routes.route`: A route a run can take, and the step a run on it starts at.

`gates`: The gates this declaration adds to the gate kinds a run can open.

`gates.gate`: A decision a run can stop for, with the sentence a person reads.

`gates.gate.input`: A typed value the gate asks for, cast and constrained by its Ash type.

`gates.gate.choose`: A pick among options the gate reads from the run.

`gates.gate.action`: A way to answer the gate, and where it sends the run.

`causes`: The causes this declaration adds to the causes a run can end with.

`causes.cause`: A cause a run can end with that only this declaration produces.

`lifecycle`: What the product does when the engine pauses, ends or restores a run.

`prompt`: What the prompts read from the product.

`profile`: The product's profile defaults.

`profile.layer`: A profile layer the product adds to the engine's.

`observe`: What the admin's map of a run shows from the product.

<!-- dsl:end -->
