# engine Specification

## Purpose
The run engine: how it runs a declared flow and records what each stage did, and the rules that keep the engine free of any product.

## Requirements

### Requirement: `engine/FR-391` — the run engine names no product

The run engine — the modules under `Lagrange.Engine` — SHALL NOT reference a
product's modules: `Axonn.Build`, `Axonn.Design` or `Axonn.Studio`. A product
reaches the engine by naming it. The engine reaches a product only through
what the product declares and configuration names: the configured pipeline,
the hooks its stages carry, and the callbacks the engine documents for a gate
answer, a pause, a teardown, a restore, a prompt's method and a lane list.

The rule is measured on the source, not on intent. A reference counts whether
it is a call, an alias, a struct or a module named in a hook tuple. A
reference inside documentation does not count. The build SHALL fail when an
engine-to-product reference appears, naming the edge and its count.
Regenerating the domain-graph baseline SHALL NOT admit one, because a test
names those edges as absent independently of the baseline.

A product's words count too. The role, gate and precondition names a
product declares SHALL NOT appear as atom literals in engine source. The
engine handles them only as values read from the declaration. This change records them as
a list that may only shrink: a new product word in the engine fails the
build, and one that leaves the engine fails until its entry is deleted.
The enums a
run records (`Role`, `Pass`, `GateKind`, and the product's terminal causes)
SHALL take their values from the declared pipelines. Kinds the engine opens
itself, such as a pause, stay the engine's own declaration.

This is what lets a second product run on the engine without the engine
learning its name. The engine still depends on platform domains (model
access, sandbox, storage, tenancy, metering); those edges are allowed.

#### Scenario: the engine's source references no product {#engine/FR-391/S1}
- **WHEN** the domain reference graph of `apps/axonn/lib/axonn` is measured
- **THEN** the engine has no outbound reference to `Build`, `Design` or `Studio`
- **AND** a reference added to any of them fails the build with the edge named, even after the baseline is regenerated

#### Scenario: a product is measured and depends on the engine {#engine/FR-391/S2}
- **WHEN** the domain reference graph is measured
- **THEN** `Build` is one of its nodes, so a reference from or to the product namespace cannot go unmeasured
- **AND** `Build` and `Design` each reference the engine

#### Scenario: the engine's product words only shrink {#engine/FR-391/S3}
- **WHEN** the atom literals in the engine's source are collected and matched against the role, gate and precondition names that the configured pipeline declares, or that today's product declared
- **THEN** every match is one the recorded list names for that file
- **AND** a product word added to an engine module fails the build, naming the file and the word
- **AND** a recorded word that no longer appears fails the build until its entry is deleted

### Requirement: `engine/FR-399` — a pipeline declares the artifact types its stages exchange

A pipeline SHALL declare every artifact type its stages consume or produce,
in the `artifacts` section of its flow declaration (`Lagrange.Engine.Flow`). A declaration
SHALL name the type and where its bytes live: `:inline` (a map in the
artifact row), `:object` (bytes in tenant storage), `{:record, Resource}`
(a row the product already keeps), or `:unrecorded` with a non-blank reason.
A recorded type SHALL name an `extract` hook of arity 2 taking the run and
the finished stage or decided gate. `preview` (arity 1) and `diff`
(arity 2) are optional. The engine SHALL NOT name a product's type: every
product type it handles is read from the run's pipeline. A type the engine
itself records, such as an executor recording, is declared by the engine in
its own declaration, as its own gate kinds are, and a pipeline declaring a
type of the same name SHALL fail to compile.

#### Scenario: a well-formed declaration compiles and is readable {#engine/FR-399/S1}
- **WHEN** a pipeline declares `artifact :plan, stored: :inline, extract: {M, :plan}` with `M.plan/2` defined
- **THEN** the pipeline compiles
- **AND** `Lagrange.Engine.Pipeline.Info.artifacts/1` returns the declaration with its storage and hooks

#### Scenario: an unrecorded type without a reason is refused {#engine/FR-399/S2}
- **WHEN** a pipeline declares `artifact :code, stored: :unrecorded` with no reason, or a blank one
- **THEN** compilation fails with a `Spark.Error.DslError` naming `code`

#### Scenario: a hook missing at its arity is refused {#engine/FR-399/S3}
- **WHEN** a type declares `extract: {M, :plan}` and `M` exports `plan/1` but not `plan/2`
- **THEN** compilation fails naming the type and `M.plan/2`

#### Scenario: a declaration through the old name {#engine/FR-399/S4}
- **WHEN** a module uses `Lagrange.Engine.Pipeline.Dsl`
- **THEN** compilation fails naming the missing module `Lagrange.Engine.Pipeline.Dsl`

### Requirement: `engine/FR-401` — the engine records an artifact for each type a completed stage produces

When a stage finishes with outcome `:ok`, the engine SHALL record one
`Lagrange.Engine.Artifact` per recorded type the stage produces, holding the
type, the run, the stage, the storage kind, the content or its ref, and a
content digest. A gate answer SHALL record the types the gate produces. A
stage that finishes with any other outcome SHALL record none. Recording
SHALL NOT fail, roll back or delay the stage: an extraction or storage error
is logged and emitted as the telemetry event `[:lagrange, :engine, :artifact,
:record_failed]` naming the stage and the type, and the run proceeds as it
would without artifacts. Recording the same stage twice SHALL leave one
artifact per type. A stage's recorded input SHALL name, under `"artifacts"`,
the newest artifact id of each type it consumes.

#### Scenario: a completed stage records its produced types {#engine/FR-401/S1}
- **WHEN** a stage producing `:plan` and `:steps` finishes `:ok`
- **THEN** the run has exactly one artifact of each type, linked to that stage, with a non-blank digest

#### Scenario: a failing extract leaves the stage finished {#engine/FR-401/S2}
- **WHEN** a stage's `extract` hook raises
- **THEN** the stage's outcome is `:ok`, the run's status is the one it had before, the run has no artifact of that type
- **AND** `[:lagrange, :engine, :artifact, :record_failed]` is emitted naming the stage and the type

#### Scenario: a failed stage records nothing {#engine/FR-401/S3}
- **WHEN** a stage producing `:plan` finishes with outcome `:unexpected_fault`
- **THEN** the run has no artifact of type `:plan`

#### Scenario: the successor's input names what it consumed {#engine/FR-401/S4}
- **WHEN** a stage consuming `:plan` begins after a stage that recorded one
- **THEN** its recorded input holds `"artifacts" => %{"plan" => id}` with that artifact's id

### Requirement: `engine/FR-402` — an artifact belongs to its run's tenant and no other

`Lagrange.Engine.Artifact` SHALL use attribute multitenancy on `tenant_id`,
set from its run. A read in one tenant SHALL NOT return another tenant's
artifact. Recording an artifact for a run of another tenant SHALL be
refused. An `:object` artifact's bytes SHALL be stored under its tenant's
storage prefix, at a key the engine derives and no caller supplies.

#### Scenario: another tenant's artifact is not visible {#engine/FR-402/S1}
- **WHEN** tenant B reads artifacts for tenant A's run, by run or by id
- **THEN** it receives none

#### Scenario: recording against another tenant's run is refused {#engine/FR-402/S2}
- **WHEN** an actor scoped to tenant B records an artifact naming tenant A's run
- **THEN** the action is forbidden and no row is written

#### Scenario: an object artifact's key sits under its tenant {#engine/FR-402/S3}
- **WHEN** `Lagrange.Storage.Objects.artifact_key/1` derives a key for any artifact
- **THEN** the key starts with `<tenant_id>/artifacts/` and contains no `..` or empty segment

### Requirement: `engine/FR-404` — a stage's key is derived from what would produce its artifacts, by one module

`Lagrange.Engine.Key` SHALL be the only derivation of content keys in the
engine; executor request keys and artifact keys SHALL be derived by it. A
stage's key SHALL be derived from these components and no others: the key
scheme version; the run's tenant; the pipeline's name; a digest of the
stage's declaration and of the compiled code of its role, hooks and executor;
the keys of the artifacts it consumes, and the fingerprints of the unrecorded
types it consumes; its recorded input with run-particular values removed
(stage, run and project ids, attempt, timestamps); the resolved profile
values its executor reads (model, fallback model, effort, max turns, tools,
platform tools, tier, provider, prompt version and instruction digest); and
the executor's identity and version. A component that cannot be derived
SHALL make the stage's key underivable, and an underivable key SHALL be a
miss.

An artifact's key SHALL be derived from its producing stage's key and its
type. For a type whose producer may answer differently to the same request
(`reuse: :never`), the key SHALL also include the artifact's content digest,
so that a regenerated upstream artifact changes every downstream key.

#### Scenario: the same components give the same key in two runs {#engine/FR-404/S1}
- **WHEN** two runs in one tenant derive a stage key from equal components, with different run ids, stage ids, attempts and timestamps
- **THEN** the two keys are equal

#### Scenario: each component changes the key {#engine/FR-404/S2}
- **WHEN** one component of a stage key differs and the others are equal
- **THEN** the key differs
- **AND** `Lagrange.Engine.Key.diff/2` names exactly that component

#### Scenario: a regenerated model artifact changes its key {#engine/FR-404/S3}
- **WHEN** two artifacts of a `reuse: :never` type share a stage key and differ in content
- **THEN** their artifact keys differ
- **AND** two artifacts of a `reuse: :by_key` type with the same stage key have the same artifact key whatever their content

#### Scenario: an underivable component is a miss {#engine/FR-404/S4}
- **WHEN** a consumed unrecorded type's fingerprint hook returns an error
- **THEN** the stage key is `:underivable` and the stage runs its executor

### Requirement: `engine/FR-405` — reuse is opt-in per artifact type and only for deterministic producers

An artifact type SHALL declare `reuse: :never` (the default) or
`reuse: :by_key`. The build SHALL refuse a `reuse: :by_key` type whose
producing stage runs an executor that does not declare itself deterministic,
which every model executor is. It SHALL refuse one stored as
`{:record, _}`, one produced by a stage that opens a gate, asks the person,
or declares an opener or after hook, and one produced alongside a
`reuse: :never` type. A stage SHALL be eligible for reuse only when every
recorded type it produces is `reuse: :by_key`.

#### Scenario: a model-produced type cannot opt in {#engine/FR-405/S1}
- **WHEN** a type declares `reuse :by_key` and its producing stage runs a model executor
- **THEN** compilation fails with a `Spark.Error.DslError` naming the type and the stage

#### Scenario: types default to never reused {#engine/FR-405/S2}
- **WHEN** a type declares no `reuse`
- **THEN** `Lagrange.Engine.Pipeline.Info.artifact/2` reports `reuse: :never`

#### Scenario: a record-stored or gated type cannot opt in {#engine/FR-405/S3}
- **WHEN** a `reuse :by_key` type is stored `{:record, _}`, or produced by a stage that opens a gate
- **THEN** compilation fails naming the type

### Requirement: `engine/FR-414` — a stage declares its executor, and every executor exposes its identity, version and determinism

Every stage SHALL run through exactly one executor. The executor is the model
harness unless the stage names a tool the pipeline declares. Every executor
SHALL expose a stable identity, a version, and whether it is deterministic.
A tool SHALL be deterministic by contract (the same consumed artifacts and
the same version give the same products) unless it declares that it reads
the outside world. The model harness SHALL NOT be deterministic.

The build SHALL fail, naming the stage and the tool, when:
- a stage names a tool the pipeline does not declare;
- a declared tool's module does not implement the engine's tool behaviour;
- a tool stage carries an option only a model stage can use: a reply schema,
  asks, a prompt or a profile.

A tool declared for use over MCP SHALL be served by the platform's existing
MCP server, in the scope a run's grant sees. No second MCP server is started.
That server SHALL be the engine's (`Lagrange.Engine.Mcp`) and SHALL name no
product: every scope it serves comes from a declaration, the run scope from
the run's pipeline and any other scope from a module a product configures.
What a grant lists and may call SHALL be what it lists and may call today.

#### Scenario: a stage with no executor runs the model harness {#engine/FR-414/S1}
- **WHEN** a stage declares no executor
- **THEN** its executor is the model harness, with identity `model_harness`, a non-empty version, and not deterministic

#### Scenario: a tool stage exposes the tool's identity and version {#engine/FR-414/S2}
- **WHEN** a stage declares a tool executor naming a declared tool
- **THEN** its executor's identity is the tool's, its version is the tool's, and it is deterministic unless the tool declares otherwise

#### Scenario: an undeclared tool refuses the build {#engine/FR-414/S3}
- **WHEN** a stage names a tool the pipeline does not declare
- **THEN** compilation fails with an error naming the stage and the tool

#### Scenario: a module that is not a tool refuses the build {#engine/FR-414/S4}
- **WHEN** a declared tool names a module that does not implement the tool behaviour
- **THEN** compilation fails with an error naming the tool and the module

#### Scenario: a tool stage with a model-only option refuses the build {#engine/FR-414/S5}
- **WHEN** a tool stage declares a reply schema
- **THEN** compilation fails with an error naming the stage and the option

#### Scenario: the run scope of the MCP server is the declared tools {#engine/FR-414/S6}
- **WHEN** the tools the configured pipeline exposes over MCP are read
- **THEN** they are the tools a run's grant sees today, in today's order, and the platform's MCP server reads its run scope from them

#### Scenario: the MCP server names no product {#engine/FR-414/S7}
- **WHEN** the MCP server's source and its variant-scoped `tools/list` answer are read
- **THEN** the source references no module of `Axonn.Build`, `Axonn.Design` or `Axonn.Studio`
- **AND** a variant-scoped grant lists today's seven tools in today's order, each still subject to its `available?/1`

### Requirement: `engine/FR-427` — the run engine is `Lagrange.Engine`

The run engine of ADR 0008's framework layer SHALL be the `Lagrange.Engine`
namespace, in `packages/lagrange_engine/lib/lagrange/engine/`, and the Ash domain
`Lagrange.Engine` SHALL hold its resources. A module named under
`Axonn.Agents` SHALL NOT exist.

The rule is measured on the compiled application, not on a list kept by
hand. A new module under `Axonn.Agents` fails the build.

The domain reference graph SHALL name the engine `Engine`. The rules that
the graph enforces for the engine, `engine/FR-391` among them, apply to that
node.

The engine's resources, tables, queue and telemetry events SHALL use the
engine's words. The run, its stages and its gates SHALL be the resources
`Lagrange.Engine.Run`, `Lagrange.Engine.Stage` and `Lagrange.Engine.Gate`. The
resources that evaluate pipelines (experiments, their arms and
assignments, golden sets, replays and replay pairs) SHALL be under
`Lagrange.Engine.Evals`, and their tables SHALL be named `engine_eval_<x>`.
Every other engine table SHALL be named `engine_<x>`, the queue that starts and settles stages
SHALL be `:stages`, and an engine telemetry event SHALL start with
`[:lagrange, :engine]`. No table, view, queue or stored job SHALL keep a name
with the old word.

Capability names and requirement ids are keys, not names, and keep the
`agents` word.

#### Scenario: no module is named under the old namespace {#engine/FR-427/S1}
- **WHEN** the modules of the compiled `:axonn` application are listed
- **THEN** none is named under `Axonn.Agents`
- **AND** the engine's Ash domain is `Lagrange.Engine`, and it holds the resources `Axonn.Agents` held

#### Scenario: a job queued under the old name still runs {#engine/FR-427/S2}
- **WHEN** the migration runs over jobs enqueued before the rename, such as one for `Axonn.Agents.Workers.RunStageWorker` on queue `agent_runs`
- **THEN** each is rewritten to the renamed worker under `Lagrange.Engine` and its queue, and runs from there
- **AND** afterwards no relation is named after a table `name-the-engine` renamed
- **AND** no job, in any state, has a worker named under `Axonn.Agents` or the queue `agent_runs`

#### Scenario: the measured graph names the engine `Engine` {#engine/FR-427/S3}
- **WHEN** the domain reference graph of `apps/axonn/lib/axonn` is measured
- **THEN** it has an `Engine` node and no `Agents` node
- **AND** the engine has no outbound reference to `Build`, `Design` or `Studio`

#### Scenario: storage and signals use the engine's words {#engine/FR-427/S4}
- **WHEN** the engine's resources, the Oban queue configuration and the engine's emitted telemetry events are listed
- **THEN** `Lagrange.Engine.Run`, `Lagrange.Engine.Stage` and `Lagrange.Engine.Gate` exist, and no resource is named `AgentRun`, `RunStage` or `DecisionGate`
- **AND** every engine resource's table starts with `engine_`, except `project_plans` and `client_errors`
- **AND** every resource under `Lagrange.Engine.Evals` has a table starting with `engine_eval_`, and no other resource does
- **AND** the stage workers run on queue `:stages`, and no queue named `:agent_runs` is configured
- **AND** no emitted event starts with `[:axonn, :agents]`

### Requirement: `engine/FR-428` — the engine treats a role by what it declares

What the run engine does for a role, a pass or a gate, beyond running it,
SHALL come from the pipeline's declaration of that role, pass or gate: which
tool ceilings its stage receives, whether its stage writes the workspace and
gets a restore point, whether its output is measured for escalation, whether
its verdict sends work back, where its escalation goes, which prompt
sections it receives, whether it suggests a profile, whether a drought is
watched, which kind it gives the run, which profile ladder a pass climbs,
and whether a gate's decided answers join the conversation.

Each capability SHALL default to giving nothing. A pipeline that declares no
capability runs its stages and gets no role-specific behaviour.

The engine's source SHALL hold no product word: no role, pass, gate or
precondition name that a product declares appears as an atom literal in
`packages/lagrange_engine/lib/lagrange/engine`. On 2026-10-15 forty engine files held such
words, recorded in `ops/baselines/engine_product_words.tsv`. This
requirement empties that record and replaces it: the build fails on any
product word in engine source, with the file and the word named.

A capability that names another role, pass or profile layer SHALL name one
the pipeline declares. The build refuses one that does not.

#### Scenario: the engine's source holds no product word {#engine/FR-428/S1}
- **WHEN** every atom literal in `packages/lagrange_engine/lib/lagrange/engine` is compared with the words every declared pipeline uses for its roles, passes, gates and preconditions
- **THEN** none matches
- **AND** `ops/baselines/engine_product_words.tsv` does not exist

#### Scenario: the build pipeline declares today's role behaviour {#engine/FR-428/S2}
- **WHEN** the capabilities `Axonn.Build.Pipeline` declares are read
- **THEN** the coder has the run's tool ceilings, writes the workspace, is measured by size, escalates to the planner's accept pass, continues the plan, suggests a profile, has droughts watched and makes the run an application
- **AND** the verifier judges and suggests a profile, the planner and coder receive the project-items sections, the planner's brief and settle passes climb the brief ladder, and the briefing answers gate joins the conversation

#### Scenario: a capability naming an undeclared role refuses the build {#engine/FR-428/S3}
- **WHEN** a pipeline declares a role whose `escalates_to` names a role no stage declares
- **THEN** compiling the pipeline fails with an error naming that role

### Requirement: `engine/FR-438` — every executor call leaves one invocation row

Every call that passes the engine dispatch SHALL leave one
`Lagrange.Engine.Invocation` row, written in the same transaction as the
stage's account, naming the run, the stage, the executor's identity and
version, the operation, a digest of the request without its run-scoped
fields, the session it ran in, when it started, and its outcome. The row
SHALL carry the call's own figures: tokens in, out, cache read and cache
write, cost, turns, tool calls and duration, and whether the call reported
them. A figure the harness reports cumulatively over a resumed session
SHALL be recorded as the reported figure less the sum of the earlier
invocations of that session in the run, so the invocations of a run sum to
what was spent. The stage's account SHALL equal the sum of its invocations.
A call that raises or fails SHALL still leave its row, with what it saw.

#### Scenario: a model call leaves one row with its identity and figures {#engine/FR-438/S1}
- **WHEN** a model stage makes one harness invocation that reports 100 tokens in, 10 out and a cost of 0.10
- **THEN** one invocation row names the run, the stage, `model_harness`, its version and the phase as its operation
- **AND** it carries 100, 10 and 0.10 and `reported?` true

#### Scenario: a resumed session's row carries only its own share {#engine/FR-438/S2}
- **WHEN** a session reports a cumulative cost of 0.30 on its first invocation and 0.45 on its resumed one, in a later stage of the same run
- **THEN** the first row carries 0.30 and the second 0.15
- **AND** the run's invocations sum to 0.45

#### Scenario: the stage's account is the sum of its rows {#engine/FR-438/S3}
- **WHEN** a stage's invocations are summed
- **THEN** each of the stage's eight account figures equals the sum
- **AND** the stage is `unreported` exactly when one of its rows is not `reported?`

#### Scenario: a failed call still leaves its row {#engine/FR-438/S4}
- **WHEN** a tool raises during its run
- **THEN** one invocation row with outcome `failed`, its duration and one tool call is written
- **AND** the stage fails with `tool_failed` as before

### Requirement: `engine/FR-442` — the engine reaches the platform only through its ports

The engine SHALL declare what it needs from the platform as four
behaviours, `Lagrange.Engine.Store`, `Lagrange.Engine.Workspace`,
`Lagrange.Engine.Tenants` and `Lagrange.Engine.Meter`, and SHALL call the
platform only through the modules `config :lagrange_engine, Lagrange.Engine` names for
them, and through the resource kernel (`Lagrange.Resource`, `Lagrange.Scope`).

No module under `Lagrange.Engine` SHALL name a module of `Accounts`,
`Billing`, `Hosting`, `Metering`, `Operators`, `Storage` or `Tenancy`, or
`Axonn.Repo`. An operator-only policy SHALL name the kernel's check, which
asks the configured operator check.

#### Scenario: the engine names no platform context {#engine/FR-442/S1}
- **WHEN** the domain reference graph is measured
- **THEN** every edge from `Engine` to `Accounts`, `Billing`, `Hosting`, `Metering`, `Operators`, `Repo`, `Storage` and `Tenancy` is 0

#### Scenario: each port has a configured implementation {#engine/FR-442/S2}
- **WHEN** the `store`, `workspace`, `tenants` and `meter` keys of `config :lagrange_engine, Lagrange.Engine` are read
- **THEN** each names a module implementing the matching port

### Requirement: `engine/FR-454` — a gate is decided by an action and typed inputs

`Lagrange.Engine.Gates.decide/4` SHALL take the gate's id, the action's name,
the inputs and `scope:`. It SHALL cast each input the action takes to its
declared type, apply the declared constraints, check each choice against
the options its source returns for the run, and fill an omitted input or
choice from its default.

A refused answer SHALL return `{:error, %Lagrange.Engine.Gate.InvalidAnswer{}}`
whose `errors` pair each failing field (or `:action`) with a message a
person can read, and SHALL leave the gate open, so the person can answer
again. An input the gate does not declare SHALL be ignored and logged, not
refused.

An accepted answer SHALL record the action's name under `"action"` and each
cast input and choice under its name in the gate's decision, then apply
the action's effect:
- `:resume` resumes the run where an answered gate resumes it today;
- `{:reruns, role}` resumes it at that role's stage;
- `{:skip_to, stage}` resumes it at the named stage, running none between;
- `:cancel` ends the run cancelled.

`decide/3`, which takes an untyped map, SHALL keep working for a gate that
declares no action, until no gate is left without one.

#### Scenario: an input outside its constraint is refused with its field {#engine/FR-454/S1}
- **WHEN** a parked run's gate declares `copies` as an integer from 1 to 5, and it is decided with `copies` 9
- **THEN** the answer is refused with an error on `copies` naming the bound, and the gate is still open

#### Scenario: an undeclared action is refused {#engine/FR-454/S2}
- **WHEN** the gate is decided with an action it does not declare
- **THEN** the answer is refused with an error on `:action`, and the gate is still open

#### Scenario: a choice outside its options is refused with its field {#engine/FR-454/S3}
- **WHEN** the gate is decided with a `tone` none of its options carries
- **THEN** the answer is refused with an error on `tone`, and the gate is still open

#### Scenario: an accepted answer records the action and the cast inputs {#engine/FR-454/S4}
- **WHEN** the gate is decided with `approve`, `copies` given as the string "2", a valid `tone`, and no `note`
- **THEN** the gate is decided with `"action" => "approve"`, `copies` 2, that tone, and `note` holding its default, and the run goes on to the next stage

#### Scenario: `skip_to` resumes at the named stage {#engine/FR-454/S5}
- **WHEN** the gate is decided with an action whose effect is `{:skip_to, :hand_over}`
- **THEN** the run's stages are `draft` then `hand_over`, and it completes without running `polish`

#### Scenario: `reruns` runs the named role again {#engine/FR-454/S6}
- **WHEN** the gate is decided with an action whose effect is `{:reruns, :draft}`
- **THEN** `draft` runs a second time and the run parks again at a new gate of the same kind

#### Scenario: `cancel` ends the run {#engine/FR-454/S7}
- **WHEN** the gate is decided with an action whose effect is `:cancel`
- **THEN** the run is cancelled and no further stage runs

### Requirement: `engine/FR-455` — an open gate's ask is one value the UI and the test kit read

`Lagrange.Engine.Gates.ask/2` SHALL return, for an open gate with a declared
ask, an `%Lagrange.Engine.Gate.Ask{}` carrying the gate's id, kind, `as`,
label, description, inputs (`%Ask.Input{}`), choices (`%Ask.Choice{}`),
actions (`%Ask.Action{}`) and `render` module. Each `{module, function}`
default and choice source SHALL be resolved against the gate's run, so the
Ask holds values, never functions.

The `page_collection` gate SHALL be declared as a modal that offers the
reference's other pages as a choice of several, every one selected by
default, answered by a primary action that designs the selected pages and
a secondary one that takes no input and designs none.

`Lagrange.Engine.Test.answer/3` SHALL decide a report's open gate by action
name and inputs and drive the run on, and SHALL raise the
`InvalidAnswer` a refused answer returns.

#### Scenario: the Ask of an open gate holds resolved values {#engine/FR-455/S1}
- **WHEN** a run of instruction "hello" parks at a gate declaring `copies` (default 1), `note` (default from the run's instruction), a `tone` choice and four actions
- **THEN** its Ask is a modal listing `copies` with default 1, `note` with default "hello", `tone` with the options `plain` and `loud`, and the four actions in declared order with their styles

#### Scenario: the page question is a modal choice of pages with two actions {#engine/FR-455/S2}
- **WHEN** the build pipeline's `page_collection` gate is read
- **THEN** it is a modal with one choice, `pages`, of several, sourced from `Axonn.Design.PageCollection.offered/1` and defaulting to all, and two actions: `generate` (primary, resumes) and `skip` (secondary, resumes, takes no input)

#### Scenario: the test kit answers by action name {#engine/FR-455/S3}
- **WHEN** a test answers a parked run with `Lagrange.Engine.Test.answer(report, :skip_polish, inputs)`
- **THEN** the returned report shows the run completed through `draft` and `hand_over`, and answering with an input outside its constraint raises `Lagrange.Engine.Gate.InvalidAnswer`

### Requirement: `engine/FR-470` — every role option names the engine code that reads it

Every option a pipeline may declare for a role SHALL be listed once, with
its type, its default, what it makes the engine do, and the engine function
that reads it. The model DSL's schema and the options' defaults SHALL come
from that list. The build's tests SHALL fail when a listed reader does not
exist or does not read its option, and when engine code reads an option the
list does not hold.

A person or coding agent SHALL be able to print, for any registered
pipeline, each role's declared options with their values and the reader of
each. The same text SHALL be kept as a page under
`docs/reference/pipelines/`, and the tests SHALL fail when a page differs
from what the declarations print.

#### Scenario: every option names a reader that reads it {#engine/FR-470/S1}
- **WHEN** the list of role options is read
- **THEN** each option names an exported engine function, and that function's source reads the option through `Lagrange.Engine.Pipelines.capability/3` or `roles_with/2`

#### Scenario: the coder's escalation is explained with its reader {#engine/FR-470/S2}
- **WHEN** `Axonn.Build.Pipeline` is explained
- **THEN** the coder's entry lists `escalates_to` as `{:planner, :accept}` and names `Lagrange.Engine.Escalation` as its reader, with a file and line

#### Scenario: a stale page is caught {#engine/FR-470/S3}
- **WHEN** a pipeline's page under `docs/reference/pipelines/` differs from what its declarations print
- **THEN** the page check fails and names the pipeline

### Requirement: `engine/FR-472` — role options are declared by concern, and their number has a ceiling

A pipeline SHALL declare a role's model options grouped by the concern they
serve: `tools`, `escalation`, `prompt` or `watch`. Each option SHALL belong
to exactly one concern and SHALL name the requirement that introduced it.
An option declared outside its concern SHALL refuse the build with an error
naming its concern. The engine SHALL read options by name, unchanged.

The number of role options SHALL NOT exceed the ceiling recorded in
`ops/baselines/role_options.ceiling`. A test SHALL fail, naming that file,
when the list grows past it.

#### Scenario: the build pipeline declares by concern and reads the same {#engine/FR-472/S1}
- **WHEN** the capabilities `Axonn.Build.Pipeline` declares are read
- **THEN** each role's options equal those `engine/FR-428/S2` names

#### Scenario: a flat option refuses the build {#engine/FR-472/S2}
- **WHEN** a pipeline declares `role_options(:worker, judges: true)`
- **THEN** compiling it fails with an error naming `judges` and the `escalation` concern

#### Scenario: an option under the wrong concern refuses the build {#engine/FR-472/S3}
- **WHEN** a pipeline declares `role_options(:worker, prompt: [judges: true])`
- **THEN** compiling it fails with an error naming `judges` and the `escalation` concern

#### Scenario: an option past the ceiling is caught {#engine/FR-472/S4}
- **WHEN** the option list holds more options than the ceiling records
- **THEN** the ceiling check fails and names `ops/baselines/role_options.ceiling`

### Requirement: `engine/FR-475` — the registry is the host's, read at run time

The pipeline registry SHALL be compiled by the host application that
registers the pipelines, not by the engine. A registry error (two
pipelines declaring one name, a ladder that does not resolve, a retired
name whose successor is not registered, or a default pipeline the list
does not hold) SHALL refuse the host's build. The engine SHALL read the
registry, and every vocabulary it derives (roles, passes, gate kinds,
terminal causes, artifact types, pipeline names), at run time from the
registry its configuration names, and no engine module SHALL read a
pipeline from configuration at compile time. A value stored before this
requirement SHALL read and cast as it did.

#### Scenario: a registry error refuses the host's build {#engine/FR-475/S1}

- **WHEN** a host module registers two pipelines that declare one
  `pipeline_name`
- **THEN** compiling that module raises, naming the duplicate

#### Scenario: the engine reads no pipeline at compile time {#engine/FR-475/S2}

- **WHEN** the engine's source under `packages/lagrange_engine/lib/lagrange/engine` is read
- **THEN** no file reads `:pipeline`, `:pipelines` or
  `:retired_pipelines` through `Application.compile_env`

#### Scenario: the vocabularies are the configured registry's {#engine/FR-475/S3}

- **WHEN** the role, pass, gate kind, terminal cause, artifact type and pipeline
  name types list their values
- **THEN** each list equals the configured registry's, and a stored string
  value such as `"coder"` casts to the same atom it cast to before

### Requirement: `engine/FR-481` — a step's state is one value, with the history of its answers

Each step of a run SHALL report exactly one of: `pending`, `running`,
`waiting`, `asking`, `approved`, `stale`, `skipped` or `failed`. A map
SHALL report each item's state. Every answer to a step's ask SHALL be
recorded with its action, its inputs, its actor and its time, in order.
The live feed, the shell and `Lagrange.Engine.Test` SHALL read the state and
the history from the same function.

#### Scenario: a rerun's history reads in order {#engine/FR-481/S1}
- **WHEN** a step is regenerated twice and then approved
- **THEN** its history lists two reruns and one approval with their actors and times, and its state is `approved`

### Requirement: `engine/FR-419` — every executor call has a request key that changes when, and only when, the request does

Every call a stage makes to its executor SHALL have a request key, derived by
`Lagrange.Engine.Key` from these components and no others:

- the stage's input key;
- the call's name and its ordinal within the stage;
- the executor's identity and version;
- a digest of the canonical request the executor receives: the rendered
  prompt or tool arguments, the resolved profile values the executor reads,
  and the files the call is given.

The canonical request SHALL normalise every value that is particular to one
run rather than to the request: run, stage and project ids, workspace and
scratch paths, harness session ids and timestamps. Two calls that make the
same request in different runs SHALL have the same key. A change to any
component SHALL change the key.

The key SHALL be computed for every call in every mode. It names the call; it
does not decide whether the call is made. A replay SHALL take the executor's
version from the recordings imported for its run, when it has any, so a
recording replays on a host whose executor reports another version.

#### Scenario: the same request in two runs has one key {#engine/FR-419/S1}
- **WHEN** two runs of the same pipeline make a call with the same input key, call, executor, version and request, in different workspaces and sessions
- **THEN** both calls have the same request key

#### Scenario: each component changes the key {#engine/FR-419/S2}
- **WHEN** one component of a call's request key differs, the others equal
- **THEN** the key differs
- **AND** comparing the two keys' components names the one that differs

#### Scenario: run-scoped values are normalised out {#engine/FR-419/S3}
- **WHEN** a rendered request names its run's id, its workspace path and its session id
- **THEN** the canonical request holds none of the three
- **AND** replacing them with another run's values leaves the digest unchanged

#### Scenario: a replay keys under the recorded version {#engine/FR-419/S4}
- **WHEN** a run replays recordings imported for it under one executor version on a host whose executor reports another
- **THEN** the run's calls are keyed under the recorded version and served from the recordings

### Requirement: `engine/FR-435` — a run row holds only the engine's state

`Lagrange.Engine.Run` SHALL hold only what the engine reads to admit, run,
pause, resume and end a run. A fact a product produces about a run SHALL be
an artifact of a type the run's pipeline declares, read as the run's newest
artifact of that type. A fact about what a run attached to in hosting SHALL
be a `hosting_attachments` row whose holder reference is the run's id. The
run SHALL NOT carry `brief`, `briefed_at`, `render`, `clients`, `items`,
`shape`, `design_request`, `project_plan_id`, `environment_id`,
`sandbox_ref`, `sandbox_provisioned_by_run?`, `start_commit_sha`,
`migrations_before`, `restore`, `released_at`, `release_attempts`,
`release_retry_at` or `release_failure`. A run that ended before this
requirement SHALL read the same brief, shape, design request, plan,
environment and release as before.

#### Scenario: the run carries none of the moved columns {#engine/FR-435/S1}
- **WHEN** the attributes of `Lagrange.Engine.Run` and the columns of `engine_runs` are listed
- **THEN** none of the eighteen moved names is among them

#### Scenario: a settled brief is an artifact the next stage can rely on {#engine/FR-435/S2}
- **WHEN** a build run's briefing settles with a render, clients and items
- **THEN** the run has a `settled_brief` artifact holding them
- **AND** the planner stage starts only after that artifact's `inserted_at`
- **AND** the briefing precondition is unmet for a run with no `settled_brief` artifact

#### Scenario: a run's sandbox is released after it stops, by hosting {#engine/FR-435/S3}
- **WHEN** a run that provisioned its sandbox is cancelled
- **THEN** its attachment is detached in the same transaction as the cancel
- **AND** hosting's sweep releases the sandbox and sets the attachment's `released_at`
- **AND** the run row is not written by the release

#### Scenario: a run from before the move reads as it did {#engine/FR-435/S4}
- **WHEN** a run's columns were backfilled into artifacts and an attachment
- **THEN** the run page shows the same brief, shape, design request, plan, environment and release state as from the columns

### Requirement: `engine/FR-436` — a stage row holds the stage

`Lagrange.Engine.Stage` SHALL hold the stage's role, pass, attempt, session
state, input handoff, self-check outcome, outcome, manifest and times. Its
reply, plan, self-check detail and size SHALL be artifacts of the stage.
Its account (tokens in, out, cache read and cache write, cost, turns, tool
calls, duration, and whether any call went unreported) SHALL be the sum of
its invocations, and a call SHALL be counted once however often its
session is resumed. The stage SHALL NOT carry `output`, `plan`,
`self_check_detail`, `size`, `input_tokens`, `output_tokens`,
`cache_read_tokens`, `cache_write_tokens`, `cost_usd`, `turns`,
`tool_calls`, `duration_ms`, `unreported` or `account_sessions`.

#### Scenario: the stage carries none of the moved columns {#engine/FR-436/S1}
- **WHEN** the attributes of `Lagrange.Engine.Stage` and the columns of `engine_stages` are listed
- **THEN** none of the fourteen moved names is among them

#### Scenario: a stage's account is the sum of its calls {#engine/FR-436/S2}
- **WHEN** a stage makes two model calls in one session, the session is resumed, and a third call is made
- **THEN** the stage's account equals the sum of the three invocations
- **AND** `Lagrange.Engine.Performance.Stages` reports the same totals for the stage's role

#### Scenario: a stage's reply and plan are its artifacts {#engine/FR-436/S3}
- **WHEN** a coder stage finishes with a plan, a reply and size facts
- **THEN** the stage has one artifact each of the engine's `stage_plan` and `stage_output` types and the build pipeline's `size` type
- **AND** the stage view shows them as it showed the columns

### Requirement: `engine/FR-437` — a message names its addressee by kind and reference

`Lagrange.Engine.Message` SHALL name what a sentence was addressed to by its
`addressee_kind` and an opaque `addressee_ref`, a uuid the owner of the
kind writes and reads. The engine SHALL NOT interpret a reference of a
kind it does not own. The message SHALL NOT carry `variant_id` or
`environment_id`.

#### Scenario: a sentence to one design keeps its design {#engine/FR-437/S1}
- **WHEN** a person addresses one finished design
- **THEN** the message has kind `design` and the design's id as its `addressee_ref`
- **AND** the design's revision history lists the message

#### Scenario: the message carries no product or hosting id {#engine/FR-437/S2}
- **WHEN** the attributes of `Lagrange.Engine.Message` are listed
- **THEN** neither `variant_id` nor `environment_id` is among them

### Requirement: `engine/FR-441` — the engine reaches the model harness only through its ports

The engine SHALL declare what it needs from a model harness as two
behaviours, `Lagrange.Engine.Harness` and `Lagrange.Engine.Models`, and SHALL
call a harness only through the modules `config :lagrange_engine, Lagrange.Engine`
names for them. No module under `Lagrange.Engine` SHALL name an
`Lagrange.ModelAccess` module.

The values that cross a port SHALL be the engine's own structs or plain
data. A credential SHALL NOT cross a port: the implementation reads it on
its own side.

#### Scenario: the engine names no model access module {#engine/FR-441/S1}
- **WHEN** the domain reference graph is measured
- **THEN** the edge from `Engine` to `ModelAccess` is 0

#### Scenario: the configured adapters implement the ports {#engine/FR-441/S2}
- **WHEN** the `harness` and `models` keys of `config :lagrange_engine, Lagrange.Engine` are read
- **THEN** the first implements `Lagrange.Engine.Harness` and the second `Lagrange.Engine.Models`

#### Scenario: an invocation runs on a fake harness {#engine/FR-441/S3}
- **WHEN** the harness port is configured to `Lagrange.Engine.Harness.Fake` and the engine starts an invocation through `Lagrange.Engine.Harness.start/1`
- **THEN** the invocation's events are the fake's, as `Lagrange.Engine.Harness.Event` structs
- **AND** no operating-system process is started

### Requirement: `engine/FR-445` — a test binds the engine's ports for itself

The engine SHALL provide `Lagrange.Engine.Test.Case`, a case template whose
tests run `async: true` with every engine port bound to its fake.
`Lagrange.Engine.Test.bind(port, implementation)` SHALL bind a port for the
calling process and every process it starts; a process outside that tree
SHALL see the configured implementation. The harness fake SHALL start no
operating-system process.

#### Scenario: a binding is the test's own {#engine/FR-445/S1}
- **WHEN** a test binds the harness to an implementation
- **THEN** the test's process and a task it starts resolve that implementation, and an unrelated process resolves the configured one

#### Scenario: the fake harness starts no process {#engine/FR-445/S2}
- **WHEN** a test under the case starts a harness invocation
- **THEN** no operating-system port is opened

### Requirement: `engine/FR-446` — a test scripts the model's replies

`Lagrange.Engine.Test.script(role, replies)` SHALL make the harness fake
answer the role's invocations in the calling test with the replies in
order. An invocation of a scripted role with no reply left SHALL raise,
naming the role and the turn.

#### Scenario: replies come in order {#engine/FR-446/S1}
- **WHEN** a role is scripted with two replies and invoked twice
- **THEN** the first invocation's result is the first reply and the second's is the second

#### Scenario: an unforeseen turn is refused {#engine/FR-446/S2}
- **WHEN** a role scripted with one reply is invoked twice
- **THEN** the second invocation raises, naming the role and turn 2

### Requirement: `engine/FR-447` — a test drives a run and reads its report

`Lagrange.Engine.Test.run(pipeline, instruction, opts)` SHALL admit and run
a run of any registered pipeline in the calling test's process until it
ends or parks at an open gate, and return a report holding the run, its
stages in order, its verdicts, its open gate if any, its artifacts and its
events. `Lagrange.Engine.Test.answer(report, decision)` SHALL decide the open
gate and continue the run the same way.

#### Scenario: a run parks and the report says where {#engine/FR-447/S1}
- **WHEN** the echo pipeline is run
- **THEN** the report holds a finished `shout` stage, a passed `heard` verdict, the `shouted` artifact and an open `echo_ack` gate

#### Scenario: answering finishes the run {#engine/FR-447/S2}
- **WHEN** the parked report's gate is answered
- **THEN** the report's run is completed with stages `shout` then `say` and no open gate

### Requirement: `engine/FR-448` — the suite knows which declarations it never reached

`Lagrange.Engine.Test.Coverage.unreached(pipeline, reports)` SHALL return
the stages, checks, gates and artifact types the pipeline declares that
no report reached: no stage of the role ran, no verdict of the check was
recorded, no gate of the kind opened, no artifact of the type was
recorded.

#### Scenario: a parked run leaves the next stage unreached {#engine/FR-448/S1}
- **WHEN** the only report is the echo pipeline parked at `echo_ack`
- **THEN** the unreached stages are `say` alone, and no check, gate or artifact type is unreached

#### Scenario: a finished run reaches everything {#engine/FR-448/S2}
- **WHEN** the reports include the echo run answered to its end
- **THEN** nothing is unreached

### Requirement: `engine/FR-450` — the engine is a package that depends on no app

The engine (`Lagrange.Engine` and every module under it, the pipeline DSL and
the behaviours a product implements included) and `Lagrange.Tracing` SHALL be
compiled from `packages/lagrange_engine` as the application `:lagrange_engine`,
the framework's one package. That application SHALL list neither `:axonn` nor any
other umbrella app among its dependencies, and `apps/axonn/lib/axonn`
SHALL hold no engine module.

#### Scenario: the engine's modules belong to its package {#engine/FR-450/S1}
- **WHEN** the modules of the application `:lagrange_engine` are listed
- **THEN** they include `Lagrange.Engine.Run`, `Lagrange.Engine.Harness` and `Lagrange.Tracing`, and the application `:axonn` lists none of them

#### Scenario: the package depends on no app {#engine/FR-450/S2}
- **WHEN** the applications `:lagrange_engine` depends on are read
- **THEN** none of `:axonn`, `:axonn_web` or `:axonn_admin` is among them

#### Scenario: the framework is one package {#engine/FR-450/S3}
- **WHEN** the application of the pipeline DSL is looked up
- **THEN** `Lagrange.Engine.Pipeline` belongs to `:lagrange_engine`, and no application `:axonn_engine_contract` is loaded

### Requirement: `engine/FR-451` — the engine reads its own configuration

The engine SHALL read its ports, pipelines, PubSub name, task supervisor
and Oban instance from `config :lagrange_engine, Lagrange.Engine`, and SHALL
read nothing from the `:axonn` application environment.

#### Scenario: the engine's keys live under its application {#engine/FR-451/S1}
- **WHEN** the running configuration is read
- **THEN** `:lagrange_engine` holds `Lagrange.Engine` with the keys `harness`, `models`, `store`, `workspace`, `tenants`, `meter`, `pipelines` and `pubsub`, and `:axonn` holds no `Lagrange.Engine` key

### Requirement: `engine/FR-452` — the host starts the engine as one child

The package SHALL provide `Lagrange.Engine.Supervisor`, which starts the
engine's processes; a host SHALL start the engine by putting that one
child in its supervision tree.

#### Scenario: one child runs the engine {#engine/FR-452/S1}
- **WHEN** the host application is running
- **THEN** `Lagrange.Engine.Supervisor` is a live, registered process

### Requirement: `engine/FR-545` — each engine event kind has a stated meaning and ordering

The engine's event kinds (`Lagrange.Engine.RunEvent.kinds/0`) SHALL each mean
and guarantee the following, and no kind SHALL be emitted that this table
does not list:

| Kind | Meaning and guarantee |
|---|---|
| `plan`, `self_check` | Emitted as each is produced, not batched at the end of the stage. |
| `stage_started`, `stage_finished` | Ordered: a stage's start precedes its finish. |
| `handoff` | Carries what was handed on. Emitted after the predecessor's `stage_finished`; not guaranteed to precede the successor's `stage_started`. |
| `gate_opened` | Carries the decision the gate awaits. |
| `gate_decided` | Carries the gate and the decision. Emitted for a rejection as well as an approval. |
| `verification_attempt` | An attempt still in progress is distinguishable from its final outcome. |
| `model_output` | Model prose as produced. Model-authored, so a different safety class from platform text. |
| `tool_call` | One row per invocation, with id, name, input, result and outcome. The result is a later `tool_call` with the same id. A failure is distinguishable from an empty result. |
| `terminal` | Exactly one per run. |
| `harness_event` | The harness's own lifecycle (a session opened, a retry waited out, a context window compacted), with its `subtype`. Platform-authored; never folded into `model_output`. |
| `page_set_bound_raised` | A design launch raised the page-set bound. Emitted by the launch, not by a stage. |
| `declaration_read_as` | A stored retired declaration was read as the one it names: `pipeline`, `from`, `to`. |
| `check_judged` | One declared check judged one stage: `stage_id`, `check`, `verdict` (`passed`, `failed`, `not_run`), `blocking`. |
| `proof_passed`, `proof_not_run` | The build proof's outcome for a change: it held, or it was not run. |
| `stage_skipped` | Written by the retired planner switch; older runs keep their rows and nothing reads them. |
| `tool_withheld` | A launch went without a tool its profile granted: `tool` and `reason`. The tool was never offered. |
| `phase_changed` | One per design phase transition, on the run's own transcript. |
| `dropped_acceptance_test` | The Verifier upheld the Coder's objection to an acceptance test: `path` and `reason`. |
| `run_restored` | What restoring a failed run did: `outcome` (`restored` or `left`) and `ref`. |
| `step_compensated`, `compensation_failed` | A failed flow undid a step (`step`), or could not (`step` and `reason`). |
| `signal_received` | A signal a flow run was sent: `name` and `payload`. |
| `artifact_recorded` | An artifact's row committed: `artifact_id` and `type`, on the producing stage. |

#### Scenario: the code's kinds and the table agree {#engine/FR-545/S1}
- **WHEN** the set `Lagrange.Engine.RunEvent.kinds/0` returns for the engine is compared with this table
- **THEN** every kind is in both

#### Scenario: a run has exactly one terminal event {#engine/FR-545/S2}
- **WHEN** a run ends, by success, failure or cancellation
- **THEN** its event log holds exactly one `terminal` event

### Requirement: `engine/FR-546` — a sweep's cost does not grow with idle tenants

The engine's per-minute sweeps SHALL make a number of queries that does not depend on how many active tenants have nothing to sweep.

#### Scenario: more idle tenants {#engine/FR-546/S1}
- **GIVEN** the query count of one pass with one tenant holding a lapsed run
- **WHEN** 50 idle tenants are added
- **THEN** the next pass makes the same number of queries and still handles that run under its own tenant

### Requirement: `engine/FR-548` — a sweep's tenant listing fetches one row per tenant

When a sweep lists the tenants holding work for a trigger, the database SHALL return one row per tenant, however many runs are due. The listing SHALL NOT leave out a tenant holding work. It MAY list a tenant whose own pass then finds nothing.

#### Scenario: a backlog {#engine/FR-548/S1}
- **GIVEN** the rows one listing of `:lapsed_stages` and of `:stranded` fetches
- **WHEN** two tenants each gain four runs due on each read
- **THEN** each listing fetches two more rows and names both tenants

#### Scenario: a run holding a sandbox {#engine/FR-548/S2}
- **GIVEN** a tenant with two stale runs, the older holding a sandbox, and a tenant whose only stale run holds a sandbox
- **WHEN** the `:stranded` trigger's scheduler runs a pass
- **THEN** both tenants are listed, the run with no sandbox gets a job, and neither run holding a sandbox does

### Requirement: `engine/FR-554` — a run records the person it acts for and reloads them for each step

Admission SHALL store on the run a reference to the actor of the caller's
scope, as the actor's resource and primary key, or `:platform` when the
caller passes `actor: :platform`. Each
step SHALL build its scope from the stored tenant and the actor reloaded
from that reference. When the actor no longer loads, the step SHALL fail
with the reason `:actor_unavailable` and SHALL NOT run its executor. A run
admitted with no stored reference SHALL keep a `nil` actor.

#### Scenario: a step acts as the person who started the run {#engine/FR-554/S1}
- **GIVEN** a cashier starts a flow from a screen
- **WHEN** its second step runs on another node after a restart
- **THEN** the step's scope carries the cashier, reloaded from the run's reference

#### Scenario: a removed person stops the run, not a stranger {#engine/FR-554/S2}
- **GIVEN** a run admitted for a person who is then removed from the company
- **WHEN** the next step is due
- **THEN** it fails with `:actor_unavailable` and its executor does not run

### Requirement: `engine/FR-555` — actions and tools a run calls are decided by that person's policies

The `{:action, resource, action}` executor and every MCP tool a run's model
calls SHALL run with the scope built in `engine/FR-554`, so the product's
Ash policies decide with that actor. A forbidden action SHALL fail the step
with the policy error and SHALL write nothing. Each step record SHALL carry
the actor reference and, for an action step, the resource and action it
ran, and `Lagrange.Engine.Flow.status/2` SHALL return them.

#### Scenario: a flow cannot do what the person cannot {#engine/FR-555/S1}
- **GIVEN** a policy that lets only a manager approve a payment
- **WHEN** a cashier's run reaches a step running the payment's `:approve` action
- **THEN** the step fails with the policy error and the payment stays unapproved

#### Scenario: the step shows who acted {#engine/FR-555/S2}
- **WHEN** a manager's run approves the payment
- **THEN** `Flow.status/2` names the manager and `Payment.approve` on that step

### Requirement: `engine/FR-562` — a flow with no model step takes process defaults

A flow declared with `flow do step ... end` that declares no step with
the `:model` executor and no `model` section SHALL compile as if it
declared `conversation(false)` and `capacity(holds_tenant_slot?: false)`,
and, when it declares no `pipeline_name`, SHALL take the underscored last
segment of its module name as its pipeline name. An option the flow
declares SHALL win over the default. A flow with a model step, and a flow
declared with roles and stages, SHALL keep the defaults it has today. Two
flows that resolve to the same pipeline name SHALL fail compilation
naming both modules.

#### Scenario: a model-free flow needs no agent options {#engine/FR-562/S1}
- **GIVEN** a flow module whose name ends in ReferenceCapture, with one step whose `run` is a module and no `pipeline_name`, `conversation` or `capacity`
- **WHEN** a run of it is admitted
- **THEN** the run belongs to no thread, takes no tenant model slot, and records the pipeline `:reference_capture`

#### Scenario: a flow with a model step keeps the conversation {#engine/FR-562/S2}
- **WHEN** a flow declares one step with the `:model` executor and no `conversation`
- **THEN** its runs belong to a thread and take a tenant slot, as before

#### Scenario: an explicit option wins {#engine/FR-562/S3}
- **WHEN** a model-free flow declares `conversation(true)`
- **THEN** its runs belong to a thread

### Requirement: `engine/FR-563` — a flow's run reads in flow words

`Lagrange.Engine.Flow.status/2` SHALL return, for a run of a flow that the
caller's scope can read, its
current `step`, the steps it finished in order, its open `asks` by step, and
its outcome, using the step names the flow declares. Every event and PubSub
payload a flow run publishes SHALL carry a `step` key with the step name.
For one release after this change lands, those payloads SHALL also carry
the `stage` and `role` keys they carry today, with the same value.

#### Scenario: a person sees the step, not the stage {#engine/FR-563/S1}
- **GIVEN** a run of a flow paused on the `:approved` step's ask
- **WHEN** `Flow.status/2` reads it
- **THEN** it answers `step: :approved` and one open ask on `:approved`, and names no stage or role

#### Scenario: old subscribers keep working for one release {#engine/FR-563/S2}
- **WHEN** a flow run moves to its next step
- **THEN** the published payload carries `step`, `stage` and `role` with the same step name

### Requirement: `engine/FR-557` — a run names its subject

Admission SHALL accept an optional `subject`, a resource module and a
primary key, and SHALL refuse it with a named reason when the caller's
scope cannot read that record. The run SHALL store the subject, its events
and PubSub payloads SHALL carry it, and `Lagrange.Engine.Flow.runs_for/2`
SHALL return the runs of one subject that the caller's scope can read,
newest first. A run admitted without a subject SHALL behave as today.

#### Scenario: a record finds its run {#engine/FR-557/S1}
- **GIVEN** a run of a month-close flow admitted with the subject of one period record
- **WHEN** `Flow.runs_for/2` reads that subject with a scope that can read it
- **THEN** it answers that run, and the run's step events carry the same subject

#### Scenario: a subject the caller cannot read is refused {#engine/FR-557/S2}
- **WHEN** a caller admits a run with the subject of a record of another tenant
- **THEN** admission is refused with a reason naming the subject, and no run is recorded

### Requirement: `engine/FR-558` — a deadline can be a moment

A `wait`'s `deadline` and a step's `deadline` SHALL accept, besides
milliseconds, `{module, function}` called as `(state, context)` that answers
a `DateTime`. The engine's clock SHALL treat the answer as the moment the
deadline passes, and a run past it SHALL continue at `on_deadline` as a run
past a deadline in milliseconds does. An answer that is not a `DateTime`
SHALL fail the step with a named reason.

#### Scenario: a deadline on a calendar day {#engine/FR-558/S1}
- **GIVEN** a wait whose deadline function answers the 25th of the month at 18:00 in the tenant's time zone
- **WHEN** the engine's clock passes that moment with no signal received
- **THEN** the run continues at the wait's `on_deadline` step

#### Scenario: a wrong answer fails the step by name {#engine/FR-558/S2}
- **WHEN** a deadline function answers `nil`
- **THEN** the wait fails with a reason naming the function, and the run does not wait forever

### Requirement: `engine/FR-559` — run transitions emit signals in their transaction

`Lagrange.Engine.Run` SHALL emit a signal in the transaction that moves a
run to `completed`, `failed`, `cancelled` or `expired`, including an
expiry that runs after another commit. Each signal SHALL carry the run
id, the pipeline, the step, the subject where there is one
(`engine/FR-557`), the outcome or reason, and the tenant. A rolled-back
transition SHALL emit nothing a durable listener receives. A product
resource SHALL be able to declare a listener on these signals, and
`mix lagrange.signals` SHALL list it.

#### Scenario: a finished run moves its subject {#engine/FR-559/S1}
- **GIVEN** a run admitted with a subject and a product listener on the run-completed signal with the durable delivery
- **WHEN** the run completes
- **THEN** the listener receives the subject and the outcome after commit, once, under the run's tenant

#### Scenario: an expired run is not silent {#engine/FR-559/S2}
- **GIVEN** a run parked on an ask whose gate's expiry passes
- **WHEN** the engine expires it
- **THEN** a listener on the run-expired signal receives the subject, in the same transaction as the run's move to `expired`

### Requirement: `engine/FR-561` — a flow may park on a spent verification bound

A flow that declares `on_bound: :park` SHALL, when its verification bound
is spent, open a gate on the failing step that carries the last verdict,
instead of failing the run with `:verification_exhausted`. Deciding the
gate SHALL resume that step with a fresh bound. A flow without the
declaration SHALL fail as before. A person resuming a stopped step SHALL
give it a fresh bound too: the rounds counted before the stop are forgiven.

#### Scenario: parking {#engine/FR-561/S1}
- **WHEN** a flow with `on_bound: :park` spends its bound
- **THEN** the run is waiting, its gate carries the last verdict, and the run is not failed

#### Scenario: the default {#engine/FR-561/S2}
- **WHEN** a flow without the declaration spends its bound
- **THEN** the run fails with `:verification_exhausted`

#### Scenario: a resumed step starts a fresh bound {#engine/FR-561/S3}
- **GIVEN** a step stopped by a person at its third attempt
- **WHEN** the person resumes it
- **THEN** the step runs again with the two earlier rounds forgiven

### Requirement: `engine/FR-573` - a flow without identity options runs as one that declares the defaults

A pipeline that declares neither `conversation` nor
`capacity.holds_tenant_slot?` SHALL be admitted, run, and counted
against the tenant's slots exactly as the same pipeline declaring
`conversation: true` and `holds_tenant_slot?: true`. Code outside
`Lagrange.Engine.Pipeline.Info` SHALL NOT read those options from the
pipeline's DSL. The gate SHALL fail on such a read, naming the file and
the line.

#### Scenario: the defaults on the real path {#engine/FR-573/S1}
- **GIVEN** two model-free flows that differ only in that the second declares `conversation: true` and `holds_tenant_slot?: true`
- **WHEN** a run of each is started for one tenant and driven to the end
- **THEN** both are admitted with the same answer, each holds one tenant slot while it runs and none after it, and both record a conversation

#### Scenario: a read that bypasses Info {#engine/FR-573/S2}
- **GIVEN** a module under `packages/lagrange_engine/lib` that reads `holds_tenant_slot?` with `Spark.Dsl.Extension.get_opt/4`
- **WHEN** the gate runs
- **THEN** it fails naming that module's file and line

### Requirement: `engine/FR-570` - a durable listener's job acts only for a member of its tenant

A durable listener's job that runs under a tenant SHALL run its action
with the stored actor only while that actor is a member of the job's
tenant. A stored actor that names no tenant SHALL be checked against
the job's tenant as well. When the check fails, the job SHALL be
cancelled with the reason `:actor_unavailable`, its action SHALL NOT
run, and the cancellation SHALL be logged with the job's id and tenant
and without the user's personal data. A job that runs without a tenant
SHALL load its stored actor as before.

#### Scenario: a member who left before the job ran {#engine/FR-570/S1}
- **GIVEN** a durable listener job stored for user U, emitted by an action U ran in tenant T
- **WHEN** U's membership of T is withdrawn and the job then runs
- **THEN** the job is cancelled with `:actor_unavailable`, its action did not run, and no row of T changed

#### Scenario: a member still in the tenant {#engine/FR-570/S2}
- **GIVEN** a durable listener job stored for user U in tenant T, and U is a member of T
- **WHEN** the job runs
- **THEN** its action runs with U as the actor and T as the tenant

#### Scenario: a job stored without a tenant {#engine/FR-570/S3}
- **GIVEN** a stored actor map holding only U's resource and id, on a job of tenant T where U holds no membership
- **WHEN** the job runs
- **THEN** it is cancelled with `:actor_unavailable` and its action did not run

### Requirement: `engine/FR-571` - a run its actor left lists the work it left done, and a member can undo it

When a run fails with `:actor_unavailable` after steps that declare a
compensation finished, the run's failure detail SHALL list each such
step under `compensation_pending`, newest first, and SHALL NOT run
those compensations. The engine SHALL offer a call that takes the run
and an actor. The call SHALL refuse unless the actor is a member of the
run's tenant whom the run's policies permit. Otherwise it SHALL run the
pending compensations as that actor, in the order a failed run
compensates, and record each result in the detail. A second call on the
same run SHALL find nothing pending and change nothing.

#### Scenario: the failure names what stays done {#engine/FR-571/S1}
- **GIVEN** a flow whose step `reserve` declares a compensation and finished, and whose next step `charge` has not started
- **WHEN** the run's actor loses its membership and the run fails with `:actor_unavailable`
- **THEN** the failure detail lists `reserve` under `compensation_pending`, and `reserve`'s compensation has not run

#### Scenario: a member undoes it once {#engine/FR-571/S2}
- **GIVEN** the failed run of S1
- **WHEN** a member of the run's tenant whom the policies permit calls the compensation twice
- **THEN** `reserve`'s compensation ran once, as that member, the detail lists it as compensated, and the second call changed nothing

#### Scenario: a stranger cannot undo it {#engine/FR-571/S3}
- **GIVEN** the failed run of S1
- **WHEN** a user who is not a member of the run's tenant calls the compensation
- **THEN** it is refused and no compensation ran

### Requirement: `engine/FR-597` - the coverage task reaches the formatter

`mix lagrange.engine.test.coverage --pipeline <module>` SHALL run the test
suite with `Lagrange.Engine.Test.CoverageFormatter` and pass each named
pipeline to it through the variable the formatter reads, so the output
holds each named pipeline's unreached declarations (`engine/FR-448`).

#### Scenario: a named pipeline is reported {#engine/FR-597/S1}
- **WHEN** the task runs with `--pipeline` naming the echo pipeline over a suite that runs no echo test
- **THEN** the output names the echo pipeline with its stage `say` among the unreached

### Requirement: `engine/FR-598` - an operator prints one run's events from a terminal

`mix lagrange.engine.run.trace <run_id>` SHALL print the run's row and
every event of the run in insertion order, each event whole. With
`--list` it SHALL print the most recent runs with their id, pipeline,
state and age. It SHALL start the engine's repo and nothing else, so no
parked run resumes.

#### Scenario: a run's events in order {#engine/FR-598/S1}
- **GIVEN** a run with three events
- **WHEN** the trace runs for its id
- **THEN** it prints the run's state and the three events in insertion order with their payloads

#### Scenario: the repo alone starts {#engine/FR-598/S2}
- **GIVEN** a parked run whose job is due
- **WHEN** the trace runs
- **THEN** the job is still available afterwards and the run is still parked

### Requirement: `engine/FR-599` - a run's timeline merges the product's spans

`mix lagrange.engine.run.timeline [<run_id>]` SHALL print a waterfall of
the run, or of the latest run with no id, in milliseconds from the run's
start: a row per stage attempt, gate and job of the run, and a row per
span that each module in `config :lagrange_engine,
Lagrange.Engine.Timeline, sources:` returns from its `spans/1` callback.

#### Scenario: a product's span joins the waterfall {#engine/FR-599/S1}
- **GIVEN** a run with two stage attempts and a configured source returning one span named `render` inside the second
- **WHEN** the timeline runs for the run
- **THEN** it prints three rows, `render` starting after the second attempt's start

#### Scenario: no sources {#engine/FR-599/S2}
- **WHEN** no sources are configured
- **THEN** it prints the engine's rows alone

### Requirement: `engine/FR-552` — a flow declares the settings a tenant may set, and a tenant row is checked against them

A flow MAY declare a `settings` section of typed keys, each with a default,
and of choices, each naming its allowed values and a default. A step
SHALL read the resolved values from its context, so a `branch` step's
`when:` function picks a coded variant from a choice. A choice without a
default SHALL fail compilation naming the flow and the choice. A tenant's settings row
for a flow SHALL be written only through an Ash action, under the
product's policy, and SHALL be refused with an error per key when a key
is unknown, a value has the wrong type, or a choice value is not allowed.
A refused write SHALL leave the previous row in force.

#### Scenario: a company sets a two-level approval over a threshold {#engine/FR-552/S1}
- **GIVEN** a flow declaring a decimal `threshold` with default 0 and a choice `route` among `:single` and `:two_level`, default `:single`
- **WHEN** a manager of company A writes `threshold: 50000, route: :two_level`
- **THEN** the row is stored as version 1 for company A, and company B still resolves the defaults

#### Scenario: an unknown key is refused by name {#engine/FR-552/S2}
- **WHEN** a write sets `treshold: 50000`
- **THEN** it is refused with an error naming `treshold`, and the stored row is unchanged

### Requirement: `engine/FR-553` — a run keeps the settings it started with

At admission a run SHALL resolve each declared setting as `code default <
tenant row` and SHALL store the resolved values with the row version on
the run. Every step of that run SHALL read the stored values, not the
current row. A run admitted before a row changes SHALL finish with the
values it stored. `Lagrange.Engine.Flow.status/2` SHALL return the stored
settings and the version.

#### Scenario: an edit mid-run changes only new runs {#engine/FR-553/S1}
- **GIVEN** a run admitted under `route: :single`, paused on its first ask
- **WHEN** the company changes the row to `route: :two_level` and the ask is answered
- **THEN** the paused run takes the `:single` branch, and a run admitted after the edit takes `:two_level`

#### Scenario: the run shows which settings it ran with {#engine/FR-553/S2}
- **WHEN** `Flow.status/2` reads a run admitted under version 3
- **THEN** it answers the resolved values and `settings_version: 3`

### Requirement: `engine/FR-604` - a tenant's flow settings are found by tenant and id

The table of `Lagrange.Engine.FlowSettings` SHALL have an index on
`(tenant_id, id)`, so a read of a tenant's settings by id does not scan
the table.

#### Scenario: the index exists {#engine/FR-604/S1}
- **GIVEN** the migrated engine database
- **WHEN** the indexes of `engine_flow_settings` are listed
- **THEN** one is keyed on `(tenant_id, id)`

### Requirement: `engine/FR-605` - a change to injected role code names the replay keys it moves

`mix precommit` SHALL fail an agent's diff, and report a person's, that
changes a `quote` inside a `defmacro` of a module under
`packages/lagrange_engine/lib` while `packages/lagrange_engine/CHANGELOG.md`
gains no line naming replay keys. Each finding SHALL name the file, the
module, and the line to add: "Replay keys move for roles that use X;
re-record with `mix fix --golden`". A change outside a `quote`, and one that
changes only formatting or comments inside it, SHALL pass.

#### Scenario: injected code changed {#engine/FR-605/S1}
- **GIVEN** a diff that changes a `quote` in a `__using__` of the engine and no CHANGELOG line naming replay keys
- **WHEN** `mix precommit` runs
- **THEN** it fails an agent and reports a person, naming the file, the module and the CHANGELOG line

#### Scenario: the CHANGELOG names it {#engine/FR-605/S2}
- **GIVEN** the same diff and an added CHANGELOG line naming replay keys
- **WHEN** the step runs
- **THEN** it reports nothing

#### Scenario: nothing injected changed {#engine/FR-605/S3}
- **GIVEN** a diff that changes a function outside any `quote`, or only the formatting or comments inside one
- **WHEN** the step runs
- **THEN** it reports nothing

### Requirement: `engine/FR-606` — a stopped run can be retried from the stage it stopped in

A product SHALL be able to retry a run that stopped. The retry SHALL be a successor run in the same thread, started at the stage the run stopped in with that stage's input, holding a finished copy of every stage the run finished with their artifacts, and the run's own artifacts; the product's rows SHALL be linked through its lifecycle's `on_fork/3`. The stopped run SHALL keep its record. Only a `:failed` run that is still its thread's latest SHALL be retried, so two presses retry it once.

#### Scenario: a stopped run continues from its stopped stage with what it finished {#engine/FR-606/S1}

- **GIVEN** a run that finished its first stage with a plan, an output and a run artifact, then stopped in its second stage with `:continuations_exhausted`
- **WHEN** the run is retried
- **THEN** a running successor in the same thread is at the second stage, holds a reused copy of the first stage with its plan and output, and the run artifact
- **AND** only the second stage is enqueued, with its original input, and the stopped run is still `:failed`

#### Scenario: a run that did not stop, or was already retried, is refused {#engine/FR-606/S2}

- **WHEN** a running run is retried, or a stopped run is retried a second time
- **THEN** the retry is refused as `{:not_stopped, :running}` or `:thread_moved_on`, and no run is added

### Requirement: `engine/FR-622` — the engine suite proves how a run is recorded and replayed

The engine's suite SHALL prove, on the counting executor, that a recorded run keeps one recording per call, that a failed store costs only the recording, that a run with no mode is live, that only the house tenant records, that a replay reaches the recorded state without calling the executor, that a miss names its key and what differs, that only a replay origin replays, and that a served call is not spend.

#### Scenario: a recorded run keeps one recording per call {#engine/FR-622/S1}
- **GIVEN** a run admitted in the house tenant with executor mode `record`
- **WHEN** it is driven to its end
- **THEN** each executor call has a recording of its tenant holding reply lines and effects, and the run holds as many recordings as calls

#### Scenario: a recording that cannot be stored costs only the recording {#engine/FR-622/S2}
- **GIVEN** the next recording store fails
- **WHEN** a run in `record` is driven to its end
- **THEN** it ends in the state and terminal cause a live run ends in, and its call is listed as unrecorded

#### Scenario: a run with no mode is live and records nothing {#engine/FR-622/S3}
- **GIVEN** a run admitted with no executor mode
- **WHEN** it is driven to its end
- **THEN** its mode is `:live` and none of its calls has a recording

#### Scenario: only the house tenant records {#engine/FR-622/S4}
- **GIVEN** a tenant other than the house tenant, and the house tenant
- **WHEN** each admits a run in `record`
- **THEN** the first is refused naming the house tenant, and the second is admitted in `record`

#### Scenario: a replay reaches the recorded state {#engine/FR-622/S5}
- **GIVEN** a recorded run
- **WHEN** a run with the same inputs is admitted in `replay` and driven to its end
- **THEN** it has the recorded run's state and artifacts, and the executor was not called

#### Scenario: a miss names the key and what differs {#engine/FR-622/S6}
- **GIVEN** a recorded run
- **WHEN** a run in `replay` is driven through another stage of the same executor
- **THEN** it ends with terminal cause `:recording_missing`, its detail names the missing key and `differs_in` is `["input_key"]`, and the executor was not called

#### Scenario: a live origin cannot replay {#engine/FR-622/S7}
- **GIVEN** the house tenant
- **WHEN** a run is admitted in `replay` with origin `:live`
- **THEN** it is refused naming the origin

#### Scenario: a served call is not spend {#engine/FR-622/S8}
- **GIVEN** a recorded run and the tenant's spend
- **WHEN** a replay of it is driven to its end
- **THEN** each of its calls is an invocation of origin `:replayed` with the recorded call's figures and recording, and the tenant's spend is unchanged

### Requirement: `engine/FR-607` — a flow step can start its child detached and join it at a later step

A flow step declared `detached: true` SHALL start its child run and let the parent go on without waiting. The step it names in `joins_at:` SHALL read the child's outcome when the parent reaches it and SHALL NOT wait. A child that has finished gives its outcome. A child still running SHALL be cancelled, and the join reads the last result the child recorded, or none. A signal the parent receives while the child runs, and that the step names in `forwards:`, SHALL be delivered to the child. A detached child's failure SHALL be recorded on the parent and SHALL NOT fail it. The parent's end SHALL cancel a detached child that is still running. A flow step without `detached:` SHALL behave as before.

#### Scenario: the parent goes on while the child runs {#engine/FR-607/S1}

- **WHEN** a step starts a detached child, and the parent's next stage opens a gate
- **THEN** the gate opens while the child is still running

#### Scenario: the join takes the last result of a running child {#engine/FR-607/S2}

- **WHEN** the parent reaches the join while the child is running and has recorded one result
- **THEN** the child is cancelled, and the join reads that result

#### Scenario: a named signal is forwarded {#engine/FR-607/S3}

- **WHEN** the step forwards `plan_revised` and the parent receives `plan_revised` while the child runs
- **THEN** the child receives `plan_revised` with the same payload

#### Scenario: a failed child does not fail the parent {#engine/FR-607/S4}

- **WHEN** a detached child fails
- **THEN** the parent records the child's failure, keeps running, and its join reads the failure

### Requirement: `engine/FR-623` — a run can be paused while its finished step is checked

A person's pause on a running run with no open stage SHALL park the run on
its newest stage when that stage finished `:ok` and has not handed off. The
pause SHALL end that stage's after-checks in flight, and the stage SHALL NOT
hand off while the run is paused. Resuming SHALL settle the stage again: its
after-checks run anew and the run goes where they route it. A run whose
newest stage has handed off, or failed, SHALL still refuse the pause.

#### Scenario: a pause during the after-checks parks the run on that step {#engine/FR-623/S1}

- **GIVEN** a running run whose stage finished `:ok` and whose after-check is running
- **WHEN** a person pauses the run
- **THEN** a `:paused` gate opens on that stage, the check is ended, and no hand-off is recorded

#### Scenario: resuming runs the step's checks again and moves on {#engine/FR-623/S2}

- **GIVEN** a run paused during its stage's after-checks
- **WHEN** the person resumes it
- **THEN** the after-checks run again and the run goes where they route it

#### Scenario: a step that handed off is not paused {#engine/FR-623/S3}

- **GIVEN** a running run whose newest stage has handed off and opened no new stage
- **WHEN** a person pauses the run
- **THEN** the pause is refused with `:no_open_stage`

### Requirement: `engine/FR-618` - a live topic belongs to one tenant

A run's, an image batch's and a host request's live topic SHALL name its
tenant, and the engine SHALL join a process to a topic only for the tenant
the topic names. A process that subscribed for one tenant SHALL receive no
event of another.

#### Scenario: a run's events reach its own tenant {#engine/FR-618/S1}
- **WHEN** two tenants each follow a run, and one run emits an event
- **THEN** only the follower of that run's tenant receives it

#### Scenario: a topic of another tenant is refused {#engine/FR-618/S2}
- **WHEN** a process joins a topic with a tenant the topic does not name
- **THEN** it is refused and subscribed to nothing

#### Scenario: a nil tenant cannot widen a run's topic {#engine/FR-618/S3}
- **WHEN** an event has no tenant of its own
- **THEN** it is published on its run's tenant's topic

#### Scenario: a project's news is on its tenant's topic {#engine/FR-618/S4}
- **WHEN** a host request is created for a project
- **THEN** a subscriber of the same project under another tenant hears nothing

### Requirement: `coding-loop/FR-2043` - a slot is cleared of a dead loop's processes

When a slot of the host's pool is switched to its next loop, the runner
SHALL stop every process whose working directory lies inside the slot
before it resets and cleans the checkout, so a coder or test left by a
loop that ended never fails the next loop's placement.

#### Scenario: a process left in a slot {#coding-loop/FR-2043/S1}
- **GIVEN** a slot whose checkout holds a process started inside it that keeps writing files under `tmp/`
- **WHEN** the slot is switched to a new branch for its next owner
- **THEN** the switch returns `:ok`, the process is no longer running and the checkout is clean

### Requirement: `engine/FR-611` — the engine kit runs one stage of a run

`Lagrange.Engine.Test.run_stage(run, role, scope, opts)` SHALL begin `role`'s stage of `run` with the key the engine derives for it, execute it in the calling process, and return the stage. `retry: true` SHALL run it as a person's retry. `Lagrange.Engine.Test.stage_key(run, role)` SHALL return the key that stage would be begun with, as the stage row stores it, or `nil` when none can be derived.

#### Scenario: a second stage with the same inputs is served from the first {#engine/FR-611/S1}
- **GIVEN** two runs of a pipeline whose `render` stage reuses by key, with the same instruction
- **WHEN** a test calls `run_stage(run, :render, scope)` on each
- **THEN** both stages complete with the same `key`, and the counting tool ran once

#### Scenario: an underivable key {#engine/FR-611/S2}
- **GIVEN** a run whose `draft` stage never reuses
- **WHEN** a test calls `stage_key(run, :draft)`
- **THEN** it returns `nil`

### Requirement: `engine/FR-612` — the engine kit follows a stage's verdicts

`Lagrange.Engine.Test.follow(run, stage, answers)` SHALL take answers as `{check, :passed | :failed | :not_run, detail}` tuples, route them as the run's pipeline routes those checks' verdicts for the stage's step, and return the run. `Lagrange.Engine.Test.judge(run, stage)` SHALL run the step's after-checks on the stage's recorded artifacts, then follow their verdicts the same way.

#### Scenario: a failed proof sends the run back {#engine/FR-612/S1}
- **GIVEN** a pipeline whose `coder` step routes a failed `:proof` check back to `coder`, and a finished `coder` stage
- **WHEN** a test calls `follow(run, stage, [{:proof, :failed, %{"failures" => 1}}])`
- **THEN** the returned run's current stage is `coder` with the next attempt

#### Scenario: judging a recorded output {#engine/FR-612/S2}
- **GIVEN** a finished stage whose recorded artifact its after-check passes
- **WHEN** a test calls `judge(run, stage)`
- **THEN** the run advances to the step the pipeline names after a pass

### Requirement: `engine/FR-613` — a test binds the run port's adapter

`Lagrange.Engine.Test.bind(Lagrange.Engine.Port.AgentRuns, adapter)` SHALL make `Lagrange.Engine.Port.AgentRuns.impl/0` return `adapter` in the test and the processes it starts, and in no other test. A test that binds none SHALL get the port's configured default.

#### Scenario: two async tests choose different adapters {#engine/FR-613/S1}
- **GIVEN** two `async: true` tests, one binding `Lagrange.Engine.Port.Fake` and one binding nothing
- **WHEN** each calls `Lagrange.Engine.Port.AgentRuns.impl/0` from a `Task`
- **THEN** the first reads `Lagrange.Engine.Port.Fake` and the second the configured default

### Requirement: `engine/FR-614` — the engine suite proves recorded runs

The engine's suite SHALL prove three things about recorded runs:

- a run recorded in the house tenant keeps each executor call's reply and effects under the call's key;
- a replayed run is served from its recording and never calls the executor;
- a recording is never served to a run of another tenant.

#### Scenario: a recorded run keeps its calls {#engine/FR-614/S1}
- **GIVEN** a run admitted in the house tenant with executor mode `record`
- **WHEN** it is driven to its end on the counting executor
- **THEN** each executor call has an `:executor_recording` artifact whose key is the call's key, holding its lines and effects

#### Scenario: a replay never calls the executor {#engine/FR-614/S2}
- **GIVEN** that recorded run
- **WHEN** a run with the same inputs is admitted with executor mode `replay` and driven to its end
- **THEN** it ends as the recorded run did, and the counting executor was not called

#### Scenario: a recording is not served across tenants {#engine/FR-614/S3}
- **GIVEN** that recording and a tenant other than the house tenant
- **WHEN** a run of that tenant with the same inputs is admitted with executor mode `replay`
- **THEN** no stage is served from the recording, and the run ends with terminal cause `:recording_missing`

### Requirement: `engine/FR-572` - a signal is acknowledged only when it was written

`Lagrange.Engine.Port.AgentRuns.signal/4` SHALL answer `:ok` only when
the signal was written to the run. It SHALL decide whether the run is
over under the run's lock, in the same transaction that would write the
signal. A run found over SHALL answer
`{:error, %Refused{reason: :run_finished}}` with the run's state as
detail, whether it ended before the call or between the call's read and
the lock.

#### Scenario: the run ends during the call {#engine/FR-572/S1}
- **GIVEN** a waiting run, and a test seam that completes it after the facade read it and before the engine locks it
- **WHEN** a caller signals it
- **THEN** the call answers `{:error, %Refused{reason: :run_finished, detail: :completed}}`, and the run holds no new `:signal_received` event

#### Scenario: a waiting run takes the signal {#engine/FR-572/S2}
- **GIVEN** a waiting run
- **WHEN** a caller signals it
- **THEN** the call answers `:ok` and the run holds one `:signal_received` event with the payload

### Requirement: `engine/FR-593` - a signal written before the run ended is acknowledged

A signal whose write committed while the run was live SHALL be answered `:ok`, even when the run ends before the call returns.

#### Scenario: the run ends after the write {#engine/FR-593/S1}
- **GIVEN** a waiting run, and a test seam that completes it after the signal's transaction commits and before the call returns
- **WHEN** a caller signals it
- **THEN** the call answers `:ok`, and the run holds the `:signal_received` event

### Requirement: `engine/FR-594` - a platform signal a run refuses is told

When the platform itself signals a run, as a child's ending signals its parent or a media job signals its run, and the run refuses, the refusal SHALL be logged with the sender, the run and the reason. A refusal because the run is over SHALL be logged at debug; any other refusal SHALL be logged as a warning and emitted as telemetry.

#### Scenario: a parent already over {#engine/FR-594/S1}
- **GIVEN** a child flow run whose parent has completed
- **WHEN** the child ends
- **THEN** a debug line names the parent run and `:run_finished`, and no refusal telemetry is emitted

#### Scenario: an unexpected refusal {#engine/FR-594/S2}
- **GIVEN** a media job whose run's signal answers an error other than `:run_finished`
- **WHEN** the job finishes
- **THEN** a warning names the sender, the run and the reason, and `[:lagrange, :engine, :signal, :refused]` is emitted once

### Requirement: `engine/FR-595` - a driven run's listeners run in the test that drove it

When a test drives a run to its end, the jobs its terminal signals queued for listeners SHALL run before the drive returns, and the drive's result SHALL name them. A drive told to skip them SHALL log that it did.

#### Scenario: a listener on run completion {#engine/FR-595/S1}
- **GIVEN** a product listener on `run_completed` delivered by `AshOban.Signals`
- **WHEN** a test drives a run to completion
- **THEN** the listener has run once for that run, and no job naming the run is left in any queue

#### Scenario: another test's effects stay {#engine/FR-595/S2}
- **GIVEN** an `:effects` job queued by another run
- **WHEN** a test drives its own run to completion
- **THEN** the other job is still queued
