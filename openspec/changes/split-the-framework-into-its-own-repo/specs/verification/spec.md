## MODIFIED Requirements

### Requirement: `verification/FR-064` — the gate tools are a framework package any project configures

The generic gate tools SHALL live in the framework package `packages/gatehouse`.
That package SHALL depend on nothing beyond Elixir, Mix and ExUnit, and no
file under its `lib` SHALL name an `Axonn`, `AxonnWeb` or `Ops` module or an
`apps/`, `packages/` or `ops/` path. It SHALL read a project's settings from
`.gatehouse.exs` at the project root, and only in `Gatehouse.Config`. A
project's gate steps SHALL come from the module that file names under
`gates:`, which implements the `Gatehouse.Gate` behaviour. A check that
reports findings SHALL implement `Gatehouse.Check`, and the diff planner
SHALL implement `Gatehouse.Planner`. Every public module of the package
SHALL carry a `@moduledoc`, and its `mix.exs` SHALL list the files a hex
package ships.

#### Scenario: the package names no product {#verification/FR-064/S1}
- **WHEN** every file under `packages/gatehouse/lib` and `packages/gatehouse/mix.exs` is read
- **THEN** none names `Axonn`, `AxonnWeb`, `Ops.`, `apps/`, `packages/` or `ops/`
- **AND** `mix.exs` declares no dependency other than `ex_doc` for `:dev`

#### Scenario: Axonn's gates plug in through the config file {#verification/FR-064/S2}
- **WHEN** the root `.gatehouse.exs` is read and the module it names under `gates:` is loaded
- **THEN** that module is `Ops.Gates` and declares `@behaviour Gatehouse.Gate`
- **AND** its `steps(:precommit)` returns `Gatehouse.Step` structs with the same names, in the same order, as the table in `docs/agents/gates.md`

#### Scenario: every public module is documented {#verification/FR-064/S3}
- **WHEN** each module compiled from `packages/gatehouse/lib` is inspected
- **THEN** each has a `@moduledoc` that is not `false`, or is a Mix task with a `@shortdoc`

### Requirement: `verification/FR-065` — no tool is loaded by path

No file under `apps/`, `packages/` or `ops/lib`, and no root
`mix.exs` or `.gatehouse.exs`, SHALL call `Code.require_file` on a file
under `ops/lib`. Root `mix.exs` and every umbrella app that uses `Ops.*`
SHALL take `ops/` as the path dependency `:axonn_ops` with
`only: [:dev, :test], runtime: false`. `ops/mix.exs` SHALL take `gatehouse`
the same way. The `precommit`, `prepush` and `fix` aliases SHALL run
`gatehouse.run precommit`, `gatehouse.run prepush` and `gatehouse.fix`.

#### Scenario: nothing path-loads ops code {#verification/FR-065/S1}
- **WHEN** every tracked `.ex` and `.exs` file under `apps/`, `packages/` and `ops/lib`, and root `mix.exs`, is read
- **THEN** none calls `Code.require_file` with a path containing `ops/lib`

#### Scenario: ops is a dev and test dependency {#verification/FR-065/S2}
- **WHEN** root `mix.exs`, `apps/axonn/mix.exs` and `ops/mix.exs` are read
- **THEN** the first two declare `{:axonn_ops, path: ..., only: [:dev, :test], runtime: false}`
- **AND** `ops/mix.exs` declares `{:gatehouse, path: ..., only: [:dev, :test], runtime: false}`

#### Scenario: the gate aliases call the package {#verification/FR-065/S3}
- **WHEN** root `mix.exs` is read
- **THEN** `precommit` runs `gatehouse.run precommit`, `prepush` runs `gatehouse.run prepush` and `fix` runs `gatehouse.fix`

### Requirement: `verification/FR-066` — a generated app has precommit and prepush from the package

`LagrangeGen.dependencies/0` SHALL include
`{:gatehouse, path: "vendor/gatehouse", only: [:dev, :test], runtime: false}`,
and the build's release SHALL vendor `gatehouse` beside the other framework
packages. A generated app SHALL get a `.gatehouse.exs` and the aliases
`precommit: "gatehouse.run precommit"` and
`prepush: "gatehouse.run prepush"`. Its precommit SHALL run, in order:
compile with warnings as errors, unused-dependency check, format check,
the test-hygiene check and quarantine. Its prepush SHALL run the same steps
over the whole tree, then the affected tests. In a generated app the
test-hygiene step SHALL print its findings and SHALL NOT fail the gate
(`testing/FR-054`: a generated app gets advice, never a refusal).

#### Scenario: the scaffold depends on the package {#verification/FR-066/S1}
- **WHEN** `LagrangeGen.dependencies/0` is called and the release's package list is read
- **THEN** the list holds the `gatehouse` entry with `only: [:dev, :test], runtime: false`
- **AND** the release vendors `gatehouse`

#### Scenario: a generated app's gates are the default set {#verification/FR-066/S2}
- **WHEN** `priv/base/.gatehouse.exs.eex` and `priv/base/mix.exs.eex` in `packages/lagrange_gen` are read
- **THEN** the config names the steps `compile`, `deps.unlock`, `format`, `test_hygiene` and `quarantine` for precommit, and adds `test.affected` for prepush
- **AND** `mix.exs.eex` holds the `precommit` and `prepush` aliases

#### Scenario: a hygiene finding in a generated app is advice {#verification/FR-066/S3}
- **WHEN** the generated app's `test_hygiene` step runs over a test that calls `Process.sleep/1`
- **THEN** the step prints the file, line and replacement, and its result is `:ok`

### Requirement: `verification/FR-067` — the layer and context-graph engine is `Gatehouse.Graph`

The layer map, context ranks and exports, module-reference measurement,
edge baseline and migration parser SHALL live in `packages/gatehouse` as
`Gatehouse.Graph`, which SHALL name no `Ash`, `Spark` or `Foundry` module.
`Gatehouse.Graph.violations/2` SHALL be public and pure: given edges and a
graph config, it SHALL return `Gatehouse.Finding` structs without reading
files. Edge sources beyond the AST SHALL plug in through
`Gatehouse.Graph.Source`, listed under `graph:` in `.gatehouse.exs`.
Axonn's `Ops.Layers`, `Ops.DomainGraph` and `Ops.ContextExports` SHALL
call it with Axonn's data.

#### Scenario: the engine names no framework {#verification/FR-067/S1}
- **WHEN** every file under `packages/gatehouse/lib/gatehouse/graph` and `packages/gatehouse/lib/gatehouse/graph.ex` is read
- **THEN** none names `Ash`, `Spark` or `Foundry`

#### Scenario: a rank violation is found from given edges {#verification/FR-067/S2}
- **WHEN** `Gatehouse.Graph.violations/2` is called with one edge from context `Shop.Orders` (rank 1) to `Shop.Basket` (rank 2) of one layer, and one edge back
- **THEN** one finding names the edge `Shop.Orders -> Shop.Basket` and none names `Shop.Basket -> Shop.Orders`

#### Scenario: Axonn configures the engine {#verification/FR-067/S3}
- **WHEN** the root `.gatehouse.exs` is read
- **THEN** `graph:` names `ops/layers.exs`, `ops/contexts.exs` and `ops/baselines/domain_graph.tsv`

### Requirement: `verification/FR-055` — a generated skill that lags its usage rules fails the gate

`precommit` SHALL run `mix usage_rules.sync --check` whenever the diff
touches a path that can change a skill `usage_rules.sync` generates: the
root `mix.exs` or `mix.lock`, a `packages/*/usage-rules.md`, a file under
`packages/*/usage-rules/`, a mix task under `packages/*/lib/mix/tasks/`,
or a file under `.claude/skills/`. `prepush` SHALL run it on every push.
The step SHALL fail when the sync would change any file, and its fix
SHALL be `mix usage_rules.sync --yes`, which `mix fix` runs.

#### Scenario: a package rule edited without a resync fails {#verification/FR-055/S1}
- **WHEN** a line is added to `packages/lagrange_resource/usage-rules.md` and the skills are not resynced
- **THEN** `precommit` fails on the `usage_rules` step and names `mix usage_rules.sync --yes` as its fix

#### Scenario: an unrelated diff skips the step {#verification/FR-055/S2}
- **WHEN** the diff touches only `apps/axonn/lib/axonn/webhooks/`
- **THEN** the `usage_rules` step reports itself unaffected and does not run

#### Scenario: a hand edit to a managed skill fails {#verification/FR-055/S3}
- **WHEN** a line inside the managed section of `.claude/skills/axonn-framework/SKILL.md` is changed by hand
- **THEN** the `usage_rules` step fails

### Requirement: `verification/FR-057` — Boundary opt-outs past their row are reported

`ops/baselines/boundary_opt_outs.tsv` SHALL hold, per app, the count of
modules declaring `use Boundary` with `check: [in: false` or
`check: [out: false`. `precommit` SHALL print, without failing, an app's
count above its row, naming each opt-out module not present in the last
committed count. `--write` SHALL lower rows. The shell's modules SHALL have
no opt-out.

#### Scenario: a new opt-out is reported {#verification/FR-057/S1}
- **WHEN** a module under `apps/axonn_web/lib` gains `use Boundary, check: [in: false, out: false]`
- **THEN** `precommit` prints the module and the baseline row as a finding and passes

#### Scenario: a removed opt-out lowers the row {#verification/FR-057/S2}
- **WHEN** an opt-out is removed and `--write` runs
- **THEN** the app's row falls by one and no row rises

#### Scenario: the shell has none {#verification/FR-057/S3}
- **WHEN** the baseline check reads `packages/lagrange_web_kit/lib/lagrange_web/shell/`
- **THEN** it finds no opt-out module there

### Requirement: `verification/FR-058` — a platform proposal names its consumers

Every change whose `.openspec.yaml` has `status: draft` SHALL declare a
`level:` of `platform`, `product`, `structure` or `process`. A change at
`level: platform` SHALL have a `## Consumers` section in its
`proposal.md`. The section either lists at least two consumers, the first
naming a path that exists relative to the repository root, and holds a
`Cost:` line and an `Escape hatch:` line; or it reads `one (incubating)`
and neither the proposal nor `tasks.md` names a `packages/<name>/lib`
path. The check reads each change's `proposal.md` beside its
`.openspec.yaml`. `Axonn.OpenspecCheck.Consumers.check/1`
SHALL raise naming every change that fails, and `mix openspec.check`
SHALL run it.

#### Scenario: a draft platform proposal without consumers fails {#verification/FR-058/S1}
- **WHEN** the check reads a draft at `level: platform` whose proposal has no `## Consumers` section, a draft with no `level:`, and a draft at `level: product`
- **THEN** it raises, naming the first two and not the third

#### Scenario: consumers must be two, real and costed {#verification/FR-058/S2}
- **WHEN** the check reads three platform drafts: one naming one consumer, one whose first consumer's path does not exist, and one naming two consumers (the first an existing file) with `Cost:` and `Escape hatch:` lines
- **THEN** it raises naming the first two and not the third

#### Scenario: an incubating proposal stays out of the packages, and approved changes are not read {#verification/FR-058/S3}
- **WHEN** the check reads a platform draft whose section reads `one (incubating)`, an approved change with no `level:`, and a second incubating draft whose `tasks.md` names `packages/lagrange_engine/lib/lagrange/engine/x.ex`
- **THEN** it raises naming only the third

### Requirement: `verification/FR-029` — each generic renderer has one derived suite

`LagrangeWeb.Surface.Test` SHALL keep a registry of the generic renderers
that draw declarations: gate asks, run progress, role words, terminal
causes, refusals, action forms and walls. Each entry SHALL name a derived
suite, or SHALL give a reason why it has none. `completeness/1` SHALL
name every renderer with neither.

A derived suite SHALL generate its tests from the declarations its
renderer draws. Each test SHALL be keyed
`surface:<renderer>:<declaration>/<check>`. No derived test SHALL carry
the `:playwright` tag or start a browser.

#### Scenario: an uncovered renderer is named {#verification/FR-029/S1}
- **WHEN** the registry is read, then read again with an extra renderer that has no suite and no reason
- **THEN** every kind appears, every entry has a suite or a reason, and `completeness/1` passes the first and names the extra renderer in the second

#### Scenario: derived tests are keyed and browserless {#verification/FR-029/S2}
- **WHEN** the tests of every derived suite are read
- **THEN** each subject key starts `surface:`, none is tagged `:playwright`, and the gate suite holds renders, fields, refusals and answers tests for the AskPipeline review gate

### Requirement: `verification/FR-037` — each port has one conformance suite

`Lagrange.Ports.Conformance` SHALL list each port the engine binds with
`Binding.impl/1`, and each platform port (agent runs, design, hosting,
tools). Each conformance suite SHALL declare the port it checks, the adapter
it runs against and its tier, and the registry SHALL be read from those
declarations, not from a list of paths. For each port it SHALL record:
- a conformance suite against the fake, which runs on every push;
- a suite against the real adapter, in one of these places:
  - on every push, when it needs only Postgres;
  - in a tier `docs/agents/testing.md` names;
  - or nowhere, with a reason the port declares.

`missing/1` SHALL name each port with no entry. A port whose only declared
suites run against its fake SHALL be reported as having no real adapter
suite.

#### Scenario: every port has its suites {#verification/FR-037/S1}
- **WHEN** the registry is read against the ports bound in `apps/axonn/lib` and the platform ports
- **THEN** each has an entry, no fake suite carries an excluded tier's tag, and each live suite exists in a named tier or has a reason

#### Scenario: an unregistered port is named {#verification/FR-037/S2}
- **WHEN** `missing/1` is asked about `harness` and an unknown port
- **THEN** it names only the unknown port

#### Scenario: a fake declared as live is reported {#verification/FR-037/S3}
- **GIVEN** a port whose only declared suites run against its fake adapter, and no declared reason
- **WHEN** the registry is read
- **THEN** it reports the port as having no real adapter suite, naming the port and its fake suite

### Requirement: `verification/FR-100` — the gettext step sees every msgid the app and the web kit call
The precommit `gettext` step SHALL fail when the web app's catalogue lacks a msgid that `apps/axonn_web` or `packages/lagrange_web_kit` calls, and `mix gettext.extract` in `apps/axonn_web` SHALL write that msgid back with a reference relative to the umbrella root for a kit file.

#### Scenario: a missing msgid fails the step {#verification/FR-100/S1}
- **WHEN** one msgid called from the app and one called from the kit are deleted from `default.pot` and the precommit `gettext` step runs
- **THEN** the step fails naming `priv/gettext/default.pot`

#### Scenario: extraction restores the catalogue {#verification/FR-100/S2}
- **WHEN** `mix gettext.extract` then runs in `apps/axonn_web` in dev
- **THEN** `default.pot` is byte for byte what it was before the deletion

### Requirement: `verification/FR-047` — a context's brief is printed from its declarations

`mix axonn.context.brief <Context>` SHALL print, for a context declared in
`ops/contexts.exs`: its layer, rank and allowed callees; its exports; its
Ash domains and each domain's resources and their action names; every
requirement id whose spec text names one of its modules; a test command
that runs the tests under its paths; and every gate step whose scope
covers its paths, with that step's fix. Every fact SHALL be read from a
declaration, a spec or the gate list at run time; the task SHALL write no
file. An unknown context SHALL print the declared context names and exit
non-zero.

#### Scenario: a brief lists the context's resources and gates {#verification/FR-047/S1}
- **WHEN** `mix axonn.context.brief Lagrange.Webhooks` runs
- **THEN** it prints the context's layer and rank, each of its resources with its actions, and the gate steps whose scope covers `apps/axonn/lib/axonn/webhooks`

#### Scenario: a new resource appears with no doc edit {#verification/FR-047/S2}
- **WHEN** a resource is added to a context's domain and nothing else changes
- **THEN** the next brief for that context lists it

#### Scenario: an unknown context lists the known ones {#verification/FR-047/S3}
- **WHEN** the task is run with a name `ops/contexts.exs` does not declare
- **THEN** it prints the declared names and exits non-zero

### Requirement: `verification/FR-034` — journeys are one form for pages and products

`use LagrangeWeb.Journey` SHALL declare journeys:
- each journey's state SHALL be built from `given` and `actor`, as in the
  examples kit;
- its steps SHALL be a person's acts (`visit`, `fill`, `press`,
  `answer`), run through `Phoenix.LiveViewTest`;
- each `expect` SHALL be asserted after the step before it.

A failure SHALL name the journey and the step's ordinal. This includes a
`press` of an action the page does not show. Each journey SHALL be keyed
`journey:<module>/<name>`.

A journey marked `smoke: true` SHALL be tagged `:playwright` and run in
a browser. No other journey SHALL be. The number of smoke journeys
SHALL NOT exceed the integer in `apps/axonn_web/smoke.ceiling`.

#### Scenario: a journey answers a gate through the page {#verification/FR-034/S1}
- **WHEN** a journey parks an AskPipeline run, visits it, expects the approve action and the copies field, presses approve, and expects the gate decided and gone
- **THEN** the journey passes, keyed under `journey:`, and is not tagged `:playwright`

#### Scenario: a failure names the journey and the step {#verification/FR-034/S2}
- **WHEN** one journey presses an action the page does not show, and another expects a decision that was not made
- **THEN** the first fails naming the journey, `publish_now` and step 3, and the second fails naming the journey and step 4

#### Scenario: smoke journeys stay under the ceiling {#verification/FR-034/S3}
- **WHEN** the smoke journeys are listed, and a journey without `smoke: true` is compiled
- **THEN** there is at least one, there are no more than the ceiling, each is tagged `:playwright`, and the other is not

### Requirement: `verification/FR-091` — the opt-out ratchet counts every opt-out the compiler honors
`Gatehouse.BoundaryOptOuts` SHALL count an opt-out declared in `lib`, `dev`, `test/support` or `test/promoted/*/support`, whether written as `use Boundary` or through a wrapper listed in `uses:`; and SHALL attribute it to the module that encloses the `use` line, never to a `defmodule` shown inside a documentation string.

#### Scenario: a wrapper opt-out counts {#verification/FR-091/S1}
- **WHEN** a module declares `use Lagrange.Domain` with `boundary: [check: [in: false, out: false]]`
- **THEN** it is counted exactly as the same options on `use Boundary`

#### Scenario: a defmodule in a moduledoc is not the module {#verification/FR-091/S2}
- **WHEN** a module's `@moduledoc` heredoc shows a `defmodule` before the module's own opt-out
- **THEN** the opt-out is attributed to the real module

#### Scenario: dev and test support are scanned {#verification/FR-091/S3}
- **WHEN** an opt-out is declared under `dev/`, `test/support/` or `test/promoted/<change>/support/` of a project
- **THEN** it is counted in that project's row
