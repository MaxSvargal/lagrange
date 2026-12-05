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

## The engine kit's functions

The kit ships in the package's `test_kit/` directory, compiled only in `:test`. Each public
function, by module (`testing/FR-1567`):

- `Lagrange.Engine.Test`, driving a run: `Test.run/3` admits a run and drains it until it ends
  or parks at a gate, `Test.start/3` admits a flow's run without driving it, `Test.resume/1`
  drives it on after the test acted through the product, `Test.answer/2,3` decides the open
  gate and drives on, `Test.signal/3` sends the run a signal, `Test.tick/2` moves the engine
  clock and drives the jobs due, `Test.settle/2` runs a run's stage work until it is done
  (`testing/FR-067`), `Test.until/1` stops later drives before a role's stage starts, and
  `Test.listeners/1` turns off or on the listener jobs a run's terminal signals queue for later
  drives (`engine/FR-595`). (check: kit_usage_rules)
- `Lagrange.Engine.Test`, stages and roles: `Test.run_stage/3,4` executes a role's stage in the
  calling process (`engine/FR-611`), `Test.stage_key/2` is the key it would begin with,
  `Test.follow/3` routes a finished stage on given check verdicts and `Test.judge/2` on its own
  `after` checks (`engine/FR-612`), `Test.decide/2,3` is a role's decision on a reply with no
  run, `Test.script/2` scripts a role's replies and `Test.prompts/1` reads
  the prompts it was sent, and `Test.actions/1` lists the actions every reachable gate
  declares (`testing/FR-034`). (check: kit_usage_rules)
- `Lagrange.Engine.Test`, ports and cleanup: `Test.bind/2` binds a port to an implementation
  for the test (`engine/FR-613`), `Test.bind_fakes/0` binds every port to its fake,
  `Test.stage_processes/0` lists the running stage processes, `Test.stop_started_by/1` kills
  the ones a test started (capture `test = self()` for `on_exit`), and `Test.surface/0` is this
  kit's rows of the test kit's surface (`testing/FR-055`). (check: kit_usage_rules)
- `Lagrange.Engine.Test.Report`: `Report.read/2` reads a run's report as a scope sees it. (check: kit_usage_rules)
- `Lagrange.Engine.Test.GeneratorRows`: `GeneratorRows.build/4` builds and stores a row through
  an action, `GeneratorRows.put_new_from/4` copies a key from a row into inputs that lack it,
  and `GeneratorRows.unique/0` is a fresh positive integer. (check: kit_usage_rules)
- `Lagrange.Engine.Port.Fake`, the engine port's fake: `Fake.start_link/0,1` (refused in any
  build where `Fake.enabled?/0` is false), `Fake.reset/0`, `Fake.default_starting_stage/0`,
  `Fake.emit/2,3,4` (`deliver: false` records an event without delivering it),
  `Fake.replay/2` (out of order and duplicated delivery), `Fake.open_gate/1,2`,
  `Fake.expire_gate/1` and `Fake.terminate/1,2,3` (ends a run with no `stage_finished`). (check: kit_usage_rules)
- `Lagrange.TestKit.GeneratedApp`, a generated app's suite in a workspace:
  `GeneratedApp.workspace!/2,3,4` and `GeneratedApp.hold_workspace!/2,3` (held until the
  module's tests end; call it from `setup_all`), `GeneratedApp.run!/1,2,3,4` (a file set with
  tests added, run), `GeneratedApp.probe!/2,3`, `GeneratedApp.files!/2,3`,
  `GeneratedApp.plan/1`, `GeneratedApp.tree/1`, `GeneratedApp.dependencies!/1,2`,
  `GeneratedApp.cache!/1`, `GeneratedApp.fill_cache!/0`, `GeneratedApp.codegen/2`,
  `GeneratedApp.app/0`, `GeneratedApp.esbuild_path/0`, `GeneratedApp.count!/2`,
  `GeneratedApp.findings/1`, `GeneratedApp.outcome/2`, `GeneratedApp.assert_passed!/1` and
  `GeneratedApp.tail/1,2` (the output's last 80 lines). (check: kit_usage_rules)

## Sub-rules

- `lagrange_engine:pipelines`: sections, stages, artifacts, gates.
- `lagrange_engine:flows`: steps, waits, maps, compensation.
- `lagrange_engine:checks_and_tools`: `Check`, `Tool`, `Roles.Role`.
- `lagrange_engine:seams`: the product seam behaviours.

<!-- dsl:start: written by `mix gatehouse.dsl_rules --write`; edit the extension's docs -->

## DSL reference

### `Lagrange.Deliverables.Dsl`

`deliverables`: The flows whose artifacts are handed to a person.

```elixir
deliverables do
  flow :ad do
    deliver :video, name: "{product}-{format}"
    deliver :cover, name: "{product}-cover"
  end
end
```

`deliverables.flow`: A flow, by its name or its module, and the deliverables it hands over.

```elixir
flow :ad do
  deliver :video, name: "{product}-{format}"
end
```

`deliverables.flow.deliver`: An artifact type the flow hands to a person, and its file name pattern.

```elixir
deliver :video, name: "{product}-{format}"
```

### `Lagrange.Engine.Executors.Model.Dsl`

`model`: The model executor's options, per role.

```elixir
model do
  role_options :review, escalation: [judges: true]
end
```

`model.role_options`: The options the model executor reads for one role's calls.

```elixir
role_options :review, escalation: [judges: true], tools: [grants: :run]
```

### `Lagrange.Engine.Flow.Dsl.Extension`

`flow`: The steps of the flow, in run order.

```elixir
flow do
  step :reserve, run: MyApp.Steps.Reserve
  wait :payment, on: {:signal, :paid}
  step :ship, run: MyApp.Steps.Ship
end
```

`flow.step`: A step that runs its executor once and records its result.

```elixir
step :reserve, run: MyApp.Steps.Reserve, compensate: MyApp.Steps.Reserve, queue: :stock
```

`flow.map`: One child stage per item of an earlier step's list, joined once.

```elixir
map :scripts, over: {:outline, "scenes"}, max_concurrency: 2 do
  step :write, run: MyApp.Steps.Write
end
```

`flow.map.step`: A step that runs its executor once and records its result.

```elixir
step :reserve, run: MyApp.Steps.Reserve, compensate: MyApp.Steps.Reserve, queue: :stock
```

`flow.wait`: Waits for a condition, a signal or a timer, checked by the engine's clock.

```elixir
wait :payment, on: {:signal, :paid}, deadline: :timer.hours(24), on_deadline: :remind
```

`flow.branch`: Continues at the first arm whose `{module, function}` holds, else at `else`.

```elixir
branch :size, when: [large: {MyApp.Orders, :large?}], else: :small
```

`flow.flow`: A child run of another flow on this run's input.

```elixir
flow :invoice, MyApp.InvoiceFlow, parent: :cancel
```

`flow.retire`: A step the flow no longer has; runs recorded at it resume at `resume_at`.

```elixir
retire :enrich, resume_at: :publish
```

`start_form`: The form a person starts the flow from, in the inputs and choices of a gate.

```elixir
start_form do
  title "Write an ad"
  input :topic, :string, label: "Topic"
end
```

`start_form.input`: A typed value the gate asks for, cast and constrained by its Ash type.

```elixir
input :copies, :integer, constraints: [min: 1, max: 5], default: 1, label: "Copies"
```

`start_form.choose`: A pick among options the gate reads from the run.

```elixir
choose :tone, from: {MyApp.Tones, :options}, label: "Tone"
```

`settings`: What a tenant may set for the flow, as a versioned row a run pins at admission.

```elixir
settings do
  policy MyApp.Checks.Manager
  setting :threshold, :decimal, default: 0
end
```

`settings.setting`: A typed key a tenant may set, with its code default.

```elixir
setting :threshold, :decimal, default: 0
```

`settings.choice`: A choice among the flow's coded variants, which a `branch` reads from its context.

```elixir
choice :route, [:single, :two_level], default: :single
```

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

```elixir
observability do
  slo p95: 60_000
  slo :publish, p95: 800, success: 0.99
end
```

`observability.slo`: An objective on the run, or on the step it names.

```elixir
slo :publish, p95: 800, success: 0.99
```

### `Lagrange.Engine.Pipeline.Dsl.Extension`

`identity`: The name a run records for this pipeline.

```elixir
pipeline_name :report
capacity stage_cap: 4, holds_tenant_slot?: true
```

`roles`: The roles and passes the stages name.

```elixir
roles do
  role :write, module: MyApp.Roles.Write, label: "Writing"
  pass :revision, label: "Revising"
end
```

`roles.role`: A role a stage runs, with the module implementing `Lagrange.Engine.Roles.Role`.

```elixir
role :write, module: MyApp.Roles.Write, label: "Writing"
```

`roles.retired_role`: A role rows recorded before a merge still carry; nothing writes it.

```elixir
retired_role :draft, reads_as: :write, label: "Drafting"
```

`roles.pass`: A named pass of a role that runs more than once.

```elixir
pass :revision, label: "Revising"
```

`artifacts`: The artifact types the stages and gates name.

```elixir
artifacts do
  artifact :plan, label: "Plan", extract: {MyApp.Plans, :extract}
end
```

`artifacts.artifact`: A type of output a stage or gate produces.

```elixir
artifact :plan, label: "Plan", stored: :inline, extract: {MyApp.Plans, :extract}
```

`artifacts.retired_artifact`: A type rows recorded before it was removed still carry; nothing produces it.

```elixir
retired_artifact :outline, label: "Outline"
```

`tools`: The tools the stages and the MCP server name, in the order they are listed.

```elixir
tools do
  tool :search, implementation: MyApp.Tools.Search, mcp: true
end
```

`tools.tool`: A tool a stage runs or a model call is served over MCP.

```elixir
tool :search, implementation: MyApp.Tools.Search, mcp: true
```

`checks`: The verdicts the stages name in `preconditions` and `after`.

```elixir
checks do
  check :complete_plan, judges: :plan, implementation: MyApp.Checks.CompletePlan
end
```

`checks.check`: A verdict the engine judges, records and routes.

```elixir
check :complete_plan, judges: :plan, implementation: MyApp.Checks.CompletePlan
```

`pipeline`: The stages a run moves through.

```elixir
pipeline do
  stage :write, next: {:role, :review}, produces: [:plan]
  stage :review, next: :complete, consumes: [:plan]
end
```

`pipeline.stage`: One stage of the pipeline, in run order.

```elixir
stage :write, next: {:role, :review}, produces: [:plan], after: [:complete_plan]
```

`pipeline.retired_stage`: A stage runs recorded before it was removed still carry, read as `reads_as`.

```elixir
retired_stage :draft, reads_as: :write, label: "Drafting"
```

`routes`: The routes this pipeline owns.

```elixir
routes do
  route :report, start: :write
  route :imported, parked: "Imported runs are read only"
end
```

`routes.route`: A route a run can take, and the step a run on it starts at.

```elixir
route :report, start: :write
```

`gates`: The gates this declaration adds to the gate kinds a run can open.

```elixir
gates do
  gate :review do
    label "Waiting for you to review the draft"
    action :approve, label: "Approve", style: :primary
  end
end
```

`gates.gate`: A decision a run can stop for, with the sentence a person reads.

```elixir
gate :review do
  label "Waiting for you to review the draft"
  action :approve, label: "Approve", style: :primary
end
```

`gates.gate.input`: A typed value the gate asks for, cast and constrained by its Ash type.

```elixir
input :copies, :integer, constraints: [min: 1, max: 5], default: 1, label: "Copies"
```

`gates.gate.choose`: A pick among options the gate reads from the run.

```elixir
choose :tone, from: {MyApp.Tones, :options}, label: "Tone"
```

`gates.gate.action`: A way to answer the gate, and where it sends the run.

```elixir
action :redo, label: "Draft again", inputs: [], effect: {:reruns, :write}
```

`causes`: The causes this declaration adds to the causes a run can end with.

```elixir
causes do
  cause :unsigned, label: "The contract was never signed"
end
```

`causes.cause`: A cause a run can end with that only this declaration produces.

```elixir
cause :unsigned, label: "The contract was never signed"
```

`lifecycle`: What the product does when the engine pauses, ends or restores a run.

```elixir
lifecycle do
  module MyApp.Lifecycle
  invariants [MyApp.Invariants.OneOwner]
end
```

`prompt`: What the prompts read from the product.

```elixir
prompt do
  module MyApp.PromptSource
end
```

`profile`: The product's profile defaults.

```elixir
profile do
  module MyApp.ProfileSource
  layer :campaign, scope: :project, after: :tenant
end
```

`profile.layer`: A profile layer the product adds to the engine's.

```elixir
layer :campaign, scope: :project, after: :tenant
```

`observe`: What the admin's map of a run shows from the product.

```elixir
observe do
  module MyApp.Observer
end
```

<!-- dsl:end -->
