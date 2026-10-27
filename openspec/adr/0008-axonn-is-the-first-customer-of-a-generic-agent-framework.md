# ADR 0008: Axonn is the first customer of a generic agent framework

- **Status:** accepted
- **Date:** 2026-10-15
- **Produced by:** an explore session; first carried out by
  `make-the-run-engine-product-agnostic`
- **Applies to:** `apps/axonn/lib/axonn/**`, `packages/**`
- **Amended by:** [ADR 0010](0010-one-platform-many-products.md), which moves
  `Hosting`, `Routing` and `Sandbox` from L1 to L3.
- **Supersedes:** ADR 0007's line "Spark DSL for the pipeline is deferred
  until a second pipeline (the capture roles) moves onto the same engine".
  Everything else in ADR 0007 stands.

## Context

Axonn generates designs and then sites and applications from a brief. The
next products in view also generate with agents: video, editors, and other
pipelines of agents and tools. As of 2026-10-15, the code that runs any
agent pipeline (runs, stages, gates, leases, retries, budgets, the model
harness, profiles, evals) lives in the `Agents` context together with one
product's roles and glue. The engine names `Axonn.Design` 74 times
(`ops/baselines/domain_graph.tsv`), and its role vocabulary is that
product's list of roles.

A second product written today would either fork the engine or teach it
another product's names. Both outcomes make the stable, proven part, the
engine, the part that changes with every product.

## Decision

### 1. Four layers, dependencies pointing down only

| Layer | What | Today's directories |
|---|---|---|
| **L3 products and shell** | What a person asks for and gets: the roles, prompts, hooks, artifacts and panes of one kind of generation; and the shell that hosts them | products: `design/`, `build/` (its proof steps are `Axonn.Build.Proof.*`, OPEN-037), later `video/`; shell: `studio/`, `axonn_web`, `axonn_admin`; composition root: `release/` |
| **L2 framework** | What every agent pipeline needs to run | `engine/` (`Lagrange.Engine`), `model_access/` (with `images/`, `Lagrange.ModelAccess.Images`, the image seam), `tracing/` |
| **L1 platform services** | What every product and the engine need to be sold, hosted and operated, with no generation in it | `accounts/`, `tenancy/` (with `fair_engine.ex` and the tenant workers in `tenancy/workers/`), `scope/` and `resource/` (the tenant-isolation extension), `repo/`, `billing/`, `metering/`, `routing/`, `operators/`, `passkeys/`, `storage/`, `assets/`, `mailer/`, `hosting/` (`Axonn.Hosting`) |
| **L0 libraries** | Code with no platform vocabulary | `ex_sandbox`, `ash_sandbox`; the generated-app kit (`sdk/axonn_kit`, `lagrange_ai`, `lagrange_payments`), which names what a generated app and the platform share and nothing else; candidates: the model harness (`engine/roles/model/**`), the workspace half of `storage/` |

[ADR 0010](0010-one-platform-many-products.md) amends this table: `hosting/`, `routing/` and `Sandbox` move from L1 to L3 as the app builder's `app-hosting` capability.

Every directory under `apps/axonn/lib/axonn` has a row. A new one gets a
row in the diff that creates it.

The engine depends on tenancy, metering, storage and the sandbox, so
platform services sit below the framework. The shell sits above it: Studio
shows runs, so it names the engine, and the engine never names Studio.

No L1 directory references an L2 or L3 module: none, enforced by
`platform/FR-001` and graded on every `mix test` by the domain graph
(`ops/baselines/domain_graph.tsv`; `ops/contexts.exs` assigns every directory a layer).
`Lagrange.Accounts.GuidancePreference` still lists product gate kinds as atoms
(`:design_selection`, `:page_collection`). Inside L2, `ModelAccess` and the
engine name each other, which blocks lifting either alone. (Corrected
2026-10-23: `ModelAccess` named the design product for image placement until
`move-image-placement-into-design` moved it into `Design`; the domain graph
baseline now holds no `ModelAccess` to `Design` edge, OPEN-038.) Two resources in
the engine's domain are not engine: `ProjectPlan` belongs to the build
product and `ClientError` to the shell; they wait in `Lagrange.Engine`, under
owner-neutral tables, until their owner has a domain. These are recorded
debts, paid by the change that lifts the engine; no change in the roadmap
below adds one. When the framework lifts into a package, it
reaches platform services through four ports (`Store`, `Workspace`,
`Tenants`, `Meter`) and the resource kernel, and the model harness through
two (`Harness`, `Models`); Axonn implements them (§4). Until then, direct edges downward are allowed.

`Axonn.Hosting` hosts generated applications and the workspaces stages run
in; `ex_sandbox` isolates a process. One word named two layers, so the
`Sandbox` context became `Axonn.Hosting`.

**Names follow the vocabulary, with no legacy names.** A name that a reader
must translate is renamed, and each rename is decided here and owned by one
change:

| Today | After | Owner |
|---|---|---|
| the `Agents` context | `Lagrange.Engine` | `name-the-engine` |
| `AgentRun`, `RunStage`, `DecisionGate` | `Run`, `Stage`, `Gate` | `name-the-engine` |
| tables `agent_*`, queue `:agent_runs`, events `[:axonn, :agents, ...]` | `engine_*`, `:stages`, `[:axonn, :engine, ...]` | `name-the-engine` |
| `Axonn.TestSupport.CassetteDriver`, `test/fixtures/cassettes/` | `RecordingDriver`, `test/fixtures/recordings/` | `replay-runs-from-recordings` |
| the `Sandbox` context | `Axonn.Hosting` | `name-the-platform-contexts` |
| the `ImageGeneration` context | `Lagrange.ModelAccess.Images` | `name-the-platform-contexts` |
| the top-level `Workers` namespace | the owning context (`Lagrange.Tenancy`) | `name-the-platform-contexts` |

A stored name (a worker in `oban_jobs`, a table an old node queries) gets a
transition name for one release: a stub, a view, a drained queue. Each
transition name is listed in one file and removed by a named change
(`drop-the-old-engine-names` for the engine). No module, file or directory
is called legacy, old or v2. Capability names and requirement ids
(`agents-runs`, `agents/FR-…`) are keys, not names, and stay.

A layer may name the layers below it and never the ones above. Products may
name each other: the build product names design hooks, because today's
product designs first. The domain-graph test enforces each step of this as
it lands. The first step is `engine/FR-391`: the engine names no product.

**Shape: bounded contexts, ordered in tiers.** The code is cut by domain,
and the domains are ordered by layer. Each half answers a different
question.

- **The unit is a bounded context:** one Ash domain and its namespace
  (`Lagrange.Engine`, `Lagrange.Billing`, `Axonn.Design`). Inside it, code is
  grouped by feature (a resource with its actions, changes and workers),
  never by technical kind. No top-level namespace holds one kind of module
  for every context: the top-level `Workers` namespace moved into
  `Lagrange.Tenancy`.
- **A context's public API is its domain's code interface,** plus the few
  plain modules its moduledoc names. Another context calls that API and
  never a resource, change or worker inside.
- **The layers order the contexts.** That is the only onion: it decides
  which way an edge may point, not how a context is built inside.
- **No onion inside a context.** An Ash resource is already the entity, the
  application service (its actions and policies) and the persistence
  mapping. A repository or port layer inside a context would duplicate the
  code interface.
- **Ports only at seams with a second implementation:** an outside
  service (the model CLI's `Cli.Driver`, the image provider, payments,
  object storage), a test double, or the engine's reach into L1 once it
  lifts into a package. A port is a behaviour selected by configuration;
  tests use a fake under `apps/axonn/dev/fakes/` or a scripted driver.
- **Processes are runtime structure, not code structure.** A context
  starts a process for concurrency, isolation or state, never to draw a
  boundary.
- **Enforced** by the domain-graph test, which requires the measured graph
  to equal its baseline exactly (a new edge is accepted by regenerating the
  baseline in the diff that adds it; L1-upward and engine-to-product edges
  are held at zero), and by the context-exports test (`platform/FR-003`):
  each context declares in `ops/contexts.exs` the modules others may name,
  and a reference from another context, `axonn_web` or `axonn_admin` to
  any other module of it fails the build. `boundary` already enforces
  `axonn_web`.

Rejected:
- **Feature folders with no direction.** The shape this ADR was written
  against: 17 mutually referencing pairs, and an engine that names its product 74 times.
- **An onion inside every context.** It fights Ash, and it doubles the code
  for no second implementation.
- **An OTP app per context.** It adds release boundaries and decouples
  nothing the graph test does not already measure (decisions 4 and 5).

### 2. The framework's vocabulary is closed

A framework module speaks only these terms.

What a product declares:

- **Pipeline:** a product's declaration of its roles, stages, gates,
  artifact types, checks, tools and hooks.
- **Role:** a named part in a pipeline, with its capabilities. Products call
  their roles agents; the engine does not use that word.
- **Pass:** one kind of turn a role takes, such as a planner's brief or its
  acceptance.
- **Tool:** product code that carries out a stage with no model, or that
  the model calls. It is deterministic unless it declares otherwise.
- **Hook:** product code the engine calls at a declared point. Unlike a
  check, it returns no verdict.

What a run is made of:

- **Run:** one person's request, from admission to a terminal state
  (`Lagrange.Engine.Run`).
- **Stage:** one turn of a role in a run, carried out by an executor
  (`Lagrange.Engine.Stage`). A stage is never called a step.
- **Executor:** what carries out a stage: the model harness by default, or a
  declared tool.
- **Gate:** a point where a run parks for a decision it cannot make itself
  (`Lagrange.Engine.Gate`).
- **Artifact:** what a stage produces that another stage or a person
  consumes.
- **Check:** a verdict on an artifact. A check can be a gate's input or a
  stage's `after`.
- **Profile:** the configured data that shapes an executor (model, effort,
  tools, prompt), resolved by ADR 0007's order.

How the engine keeps a run honest:

- **Key:** the identity of an artifact or an executor call, derived from
  its inputs.
- **Recording:** a stored executor call, served in place of the call when
  a run replays. Tests play recordings through `RecordingDriver`.
- **Budget:** what a run may spend before it parks at a gate.

"Job" means an Oban job and nothing else.

Designs, variants, lanes, references, plans, apps and clips are product
words. A product word in a framework module is a defect. Two tests find
one. The domain-graph test counts module references. A second test counts
atoms: the role, pass, gate and precondition names a product declares must
not appear as atom literals in engine source. The enums a run records
(`Role`, `Pass`, `GateKind`) take their values from the declared
pipelines, so the engine keeps the type and the product owns the words.

### 3. A product declares itself; the engine reads the declaration

A product declares its pipeline in the engine's Spark DSL: roles, stages,
gates, hooks and lifecycle callbacks. Configuration names which pipeline a
release runs. Spark's verifiers refuse an ill-formed pipeline at compile
time, and Spark's introspection makes the pipeline readable to the admin
atlas and to external tools.

This is code, not data. ADR 0007 decision 1 still holds: topology is code,
while profiles, prompts and experiments are versioned rows.

### 4. Extract in place, then lift

A unit moves to its own OTP app or Hex package only after its edges to the
layer above are zero in the measured graph, and its export list in
`ops/contexts.exs` is what its new app exposes. Before that point, a separate
package only moves the cycle across a `mix.exs` boundary.

The framework is built by these changes. The order is the order their specs
build on each other, and the order they archive in; code landed out of it
(5, 6 and 7 landed before 4). Changes 4, 9 and 10 are archived.

| # | Change | What the framework gains |
|---|---|---|
| 0 | `make-the-run-engine-product-agnostic` | The engine names no product. The pipeline is a Spark DSL, and hooks are checked when the product compiles |
| 1 | `name-the-engine` | The engine is `Lagrange.Engine`, its own namespace and Ash domain. Products declare agents; the engine runs them. Its resources, tables, queue and events take the vocabulary's words (`Run`, `Stage`, `Gate`, `engine_*`). A script does the move, so branches in flight re-run it |
| 2 | `let-a-run-carry-its-pipeline` | A run records which pipeline it runs, so several pipelines share one release. `config :axonn, :pipeline` becomes the default, not the only one |
| 3 | `run-capture-as-a-second-pipeline` | Capture runs on the engine as `Axonn.Design.CapturePipeline`: a second, real product pipeline. Each pipeline declares its own capacity, so captures never wait behind builds, and a run of `origin` `house` has no conversation and no bill |
| 4 | `make-the-engine-speak-only-declared-words` | Role-specific behaviour (the coder's tools, the verifier's walls, escalation routes) becomes declared role capabilities. The engine's list of product words, recorded by `make-the-run-engine-product-agnostic`, reaches zero |
| 5 | `declare-artifact-types` | An artifact is a typed, stored output of a stage. A product declares its types; a stage declares what it consumes and produces |
| 6 | `make-checks-first-class` | A check is a declared verdict on an artifact, recorded per run. A stage's `after:` and its preconditions are checks. A failing check feeds the next stage or a gate; it does not fail a person's run |
| 7 | `run-a-stage-with-a-tool` | An executor is a declared behaviour with an identity and a version. The model harness is one executor; a tool executor runs a stage with no model (a render, a build step, a transcode) |
| 8 | `key-artifacts-by-their-inputs` | An artifact's key is derived from the executor, the profile and the keys of its inputs (`Lagrange.Engine.Key`). A type whose producer is deterministic may opt into reuse within one tenant. A model stage is produced again by default, so a retry gives the person a new result |
| 9 | `replay-runs-from-recordings` | A recorded run's calls are recorded under their `Lagrange.Engine.Key`; a recording replays only within its own tenant, plus house golden sets for operators (corrected 2026-10-23, OPEN-035). This generalises the test `CassetteDriver`, renamed `RecordingDriver`, and the golden set replay (`agents/FR-284`), so evals run offline |
| 10 | `hold-a-run-to-its-budget` | A run has a budget, estimated before each stage. Reaching it parks the run at a gate the person can lift; it does not fail the run |

After those changes:

- `run-rows-hold-only-engine-state` moves product and hosting state off
  `engine_runs`, `engine_stages` and `engine_messages`: a product's facts
  become its artifacts (durable types, `declare-artifact-types`), a stage's
  account becomes the sum of its invocations (`run-a-stage-with-a-tool`),
  and a run's sandbox becomes a hosting attachment released by hosting;
- `run-history-stays-readable-and-small` compacts a finished run's events
  to object storage, so the engine's tables stop growing with every run;
- the engine lifts out of `apps/axonn`, as path-dependency packages under
  `packages/` (OPEN-036), in this order:
  - `package-the-engine-contract`: the pipeline DSL, the behaviours a
    product implements, `Key` and `Digest`, depending on `spark` alone
    (`agents/FR-440`);
  - `extract-the-resource-kernel`: `Lagrange.Resource` and `Lagrange.Scope`,
    below both the engine and the platform, with what they name supplied
    by configuration (`platform/FR-004`);
  - `run-the-model-through-a-port`: the engine declares `Harness` and
    `Models`, and `ModelAccess` implements them (`engine/FR-441`);
  - `reach-the-platform-through-ports`: `Store`, `Workspace`, `Tenants`
    and `Meter`, implemented by the contexts that own them
    (`engine/FR-442`);
  - then, after 4 and those, the engine itself becomes a package. No
    change owns that step until they land.

Platform services (L1) are packaged the same way, in two changes of their
own. `make-the-platform-name-nothing-above` moves each upward reference to
its owner and grades L1 at zero upward edges (`platform/FR-001`), with
`release/` moved to L3 as the composition root. `name-the-platform-contexts`
then gives `Sandbox`, `ImageGeneration` and `Workers` their names
(`platform/FR-002`). `every-tenant-row-carries-its-tenant` gives every
tenant-owned table, engine and platform alike, a non-null `tenant_id` and
one isolation declaration, so a package's tables carry their own tenancy.
Lifting L1 into its own app waits on these. That work has no product in it by definition: tenancy, accounts,
billing, metering, routing and operators. The shell (Studio, `axonn_web`,
`axonn_admin`) is packaged after the products' panes have moved out of it.

### 5. No new app for a surface

A layer is a namespace boundary that the domain-graph test measures. It is
not an OTP app per concern.

- **Run UI.** The run timeline, the gate panel and the artifact viewers stay
  components in the web apps that show them: `axonn_web` for the person and
  `axonn_admin` for the operator. A component every product shows lives
  under an engine-named component namespace, and one that knows a product's
  artifact lives with that product's panes. A separate UI app would add a
  release boundary and decouple nothing the graph test does not already
  measure.
- **MCP.** Axonn serves MCP from one server, and it stays one server in the
  app, not a package. The protocol module is shared infrastructure, so it
  leaves the design product for the framework: `Lagrange.Engine.Mcp`
  (`run-a-stage-with-a-tool`). Not platform services: it serves the tools
  the pipelines declare and authorizes them with the model harness's grants,
  so an L1 home would name L2. Each scope it serves comes from a
  declaration, the run's pipeline or a product's configured scope module;
  tool implementations stay in the products, and the HTTP entry stays where
  it is.

### 6. Foundry

`foundry_stack` is already a dependency (0.4.0, which brings `spark_meta`
and `spark_lint`). It introspects Ash and Spark modules into a system map
(`mix foundry.project.context`) and lints them (`foundry.lint.all`). A
pipeline declared in Spark is visible to it with no extra work. Three
touchpoints are recorded here, and none is designed yet:

- the admin atlas and Foundry's system map read the same introspection;
- a Foundry lint can run as a framework Check;
- the framework and Foundry may later share a core package.

### 7. Atoms are declared, never minted

The BEAM's atom table is finite and never collected. A declared pipeline is
the right home for a vocabulary because its words exist once the product
compiles. The framework keeps that true:

- **No atom from runtime data.** Lib code never calls `String.to_atom/1` on
  a value a person, a model, a file or a row supplied. It maps the string
  through the declaration (`Map.fetch(declared_by_name, string)`) or uses
  `String.to_existing_atom/1` and treats a miss as an unknown word, which
  the product rule turns into a logged repair, not a crash. Model replies
  and MCP tool names are runtime data.
- **Every stored atom has a closed set.** A stored `:atom` attribute is an
  `Ash.Type.Enum` or carries `one_of`. Where the set is a product's words
  (role, pass, gate kind, artifact type, executor id), its values come from
  `Lagrange.Engine.Pipelines.declared/0`; where it is the engine's own (a mode,
  a storage kind, who lifted a hold), it is a literal list in the engine.
  Ash casts stored strings with `String.to_existing_atom/1`, so a row whose
  word no declaration holds any more fails to load. A word leaves a
  declaration only as a retired entry (`retired_role`, and the same form for
  gates and artifact types), which keeps old rows readable.
- **Enforced.** Sobelow's `DOS.StringToAtom` runs over every app and
  package, not only `apps/axonn`. A reviewed exception is a line in that
  app's `.sobelow-skips` with its reason. Dev-only mix tasks are exempt by
  path.

## Consequences

- **A new product is a namespace plus one pipeline module.** It writes its
  roles, hooks and UI, and takes runs, gates, leases, budgets, the harness,
  profiles, experiments, evals and the admin for free.
- **The engine stops changing for product reasons.** A product change that
  needs the engine to change shows up as a new callback, not as a product
  name inside the engine.
- **Compile-time coupling runs from the engine to the configured pipeline.**
  It is the price of the role vocabulary being declared once.
- **Several pipelines share a release.** A run records the pipeline it runs
  (`let-a-run-carry-its-pipeline`); `config :axonn, :pipelines` lists them.
- **ADR 0007 decision 7, the atlas derived from code,** gets cheaper: the
  atlas reads the DSL instead of re-deriving the stage list.
