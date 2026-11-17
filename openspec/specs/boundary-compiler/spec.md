# boundary-compiler Specification

## Purpose
The boundary compiler, its opt-out ratchet and the adoption tool.

## Requirements

### Requirement: `verification/FR-085` — the boundary compiler runs without a warning
`apps/axonn` SHALL compile with the boundary compiler enabled and SHALL report no boundary warning in dev, test or prod; every module is in a boundary, directly or by `classify_to`.

#### Scenario: a clean compile {#verification/FR-085/S1}
- **WHEN** `apps/axonn` is compiled from scratch in dev, test and prod
- **THEN** no "not included in any boundary" warning is printed

#### Scenario: a new module outside the `Axonn` prefix {#verification/FR-085/S2}
- **WHEN** a module outside the `Axonn` prefix is added with no boundary or `classify_to`
- **THEN** the compile warns naming that module

### Requirement: `verification/FR-086` — an L1 domain keeps both libraries' options
A domain declared with the L1 domain macro SHALL keep the options it passes to the Ash domain and the options it passes to the boundary, whatever the order the two libraries apply them, and SHALL pass a `boundary:` option.

#### Scenario: Spark reads the domain's options {#verification/FR-086/S1}
- **WHEN** a domain is declared with the macro and a `fragments:` or `validate_config_inclusion?:` option
- **THEN** Spark reports the domain as an `Ash.Domain` with those options, and the module's persisted `Boundary` attribute holds the boundary's options

#### Scenario: the boundary sees its own options {#verification/FR-086/S2}
- **WHEN** a domain is declared with the macro and `check: [in: false, out: false]`
- **THEN** the boundary compiler treats the domain as an opt-out boundary

#### Scenario: a domain cannot hide its opt-out {#verification/FR-086/S3}
- **WHEN** a domain is declared with the macro and no `boundary:` option
- **THEN** the domain does not compile, and the error names `boundary:`

### Requirement: `verification/FR-087` — the opt-out baseline counts the L1 domains
`ops/baselines/boundary_opt_outs.tsv` SHALL hold a row for each app that declares an opt-out boundary under `lib`, counting the root and each L1 domain, and `precommit` SHALL report an opt-out past its row as `verification/FR-057` does.

#### Scenario: a new domain opts out {#verification/FR-087/S1}
- **WHEN** an L1 domain is added with `check: [in: false, out: false]`
- **THEN** `precommit` fails, naming the domain and the row it exceeds

#### Scenario: a domain takes real dependencies {#verification/FR-087/S2}
- **WHEN** a domain drops its opt-out for `deps:` and `--write` runs
- **THEN** the app's row falls by one and no row rises

### Requirement: `verification/FR-083` — a gate step declares the paths it reads
A gate step SHALL declare the paths it reads as globs, and the default planner SHALL skip the step when the diff touches none of them; a step that must read file content keeps its own planner.

#### Scenario: a diff outside the step's paths {#verification/FR-083/S1}
- **WHEN** a diff changes only files outside every glob a step declares
- **THEN** `mix precommit` reports that step as skipped and does not run it

#### Scenario: a diff inside the step's paths {#verification/FR-083/S2}
- **WHEN** a diff changes one file matching a step's glob
- **THEN** `mix precommit` runs that step

### Requirement: `verification/FR-088` — every Mix project with a `lib` compiles under the boundary compiler unless exempted
Every Mix project under `apps/` and `packages/` that has a `lib` directory SHALL compile with the boundary compiler enabled and SHALL report no boundary warning in dev or test, with every module in a boundary, directly or by `classify_to`. A project that cannot SHALL be named, with a reason, in the exemption file of `verification/FR-090`.

#### Scenario: a clean compile {#verification/FR-088/S1}
- **WHEN** a covered project is compiled from scratch in dev and in test
- **THEN** no "not included in any boundary" warning is printed

#### Scenario: a new module in no context {#verification/FR-088/S2}
- **WHEN** a module is added to a covered project outside every boundary's namespace, with no boundary and no `classify_to`
- **THEN** the compile warns naming that module

### Requirement: `verification/FR-089` — a boundary warning in a project fails the commit that causes it
`precommit` SHALL compile each covered package when the diff touches it, and SHALL fail on a boundary warning, naming the module the warning names and the package. Other warnings SHALL NOT fail the step.

#### Scenario: a stray module fails the gate {#verification/FR-089/S1}
- **WHEN** a diff adds a module in `axonn_engine` outside every boundary
- **THEN** `precommit` fails with the warning's module name and the package

#### Scenario: an unrelated diff skips the step {#verification/FR-089/S2}
- **WHEN** a diff touches no file of a covered project
- **THEN** the step is skipped and reports itself unaffected by the diff

### Requirement: `verification/FR-090` — an uncovered Mix project is named, and an exemption states its reason
`mix gatehouse.boundary_coverage` SHALL list every Mix project with a `lib` directory under the configured roots and fail when one neither enables the boundary compiler nor has a row with a non-empty reason in the exemption file.

#### Scenario: a project with no compiler and no exemption {#verification/FR-090/S1}
- **WHEN** a Mix project has a `lib` directory, no `:boundary` in `compilers:` and no exemption row
- **THEN** the check fails naming the project

#### Scenario: an exemption without a reason {#verification/FR-090/S2}
- **WHEN** an exemption row has an empty reason
- **THEN** the check fails naming the row, and the project stays uncovered

#### Scenario: an exemption for a project that is covered {#verification/FR-090/S3}
- **WHEN** an exemption row names a project that enables the compiler
- **THEN** the check fails naming the stale row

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

### Requirement: `verification/FR-092` — the adoption tool leaves a project warning-clean and says what it could not place
`mix gatehouse.boundary.adopt <dir>` SHALL enable the compiler in a project, add the declarations that classify every module the compiler reports (a context root as one opt-out, a stray as its own, a Mix task by `classify_to`), recompile in dev and test, and report each module it could not place without guessing.

#### Scenario: a project becomes clean {#verification/FR-092/S1}
- **WHEN** the tool runs on a project whose modules sit in no boundary
- **THEN** the dev and test compiles report no unclassified module

#### Scenario: a second run changes nothing {#verification/FR-092/S2}
- **WHEN** the tool runs again on the project it already adopted
- **THEN** no file changes

#### Scenario: a module it cannot place is reported {#verification/FR-092/S3}
- **WHEN** a module is outside every namespace root and is not a Mix task or protocol implementation, and the file has no `defmodule` the tool can edit
- **THEN** the tool lists the module and path and edits nothing for it

#### Scenario: a hint or a classification that would not hold is not offered {#verification/FR-092/S4}
- **WHEN** a namespace has a checked boundary below it, or a Mix task's `classify_to` names a module that is no boundary of the project
- **THEN** the tool offers no shared root for that namespace and lists the task as not placed, naming the target
