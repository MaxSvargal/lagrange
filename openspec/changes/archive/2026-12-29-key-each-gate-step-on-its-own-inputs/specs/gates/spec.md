## ADDED Requirements

### Requirement: `gates/FR-030` - a step declares which files its input key reads

A step MAY declare `reads:`, a list of globs whose matched files enter its input key by content and a list of globs whose matched files enter it by path alone, and MAY declare `tree:`, the reason its key is the whole tree. The input key of `testing/FR-1343` of a step with `reads:` SHALL hold the paths and blob ids of the files its content globs match and the paths, without blob ids, of the files its path-only globs match, in place of the whole tree; a step with both `reads:` and `paths:` SHALL be keyed on both; a step with `tree:` SHALL be keyed on the whole tree. `reads:` and `tree:` SHALL NOT change whether a diff reaches a step, which steps a gate lists, or the arguments a step runs with.

#### Scenario: a tick runs none of the code-only steps {#gates/FR-030/S1}
- **GIVEN** a fixture repository whose precommit has `compile`, a step with a `scope:` and `reads:` over `lib/**`, a step with `paths: ["test/**"]` and a step with `reads:` of path-only `**`, a green run, and a diff from the base that reaches `lib/`
- **WHEN** one line of `openspec/changes/a/tasks.md` changes and precommit runs
- **THEN** the three steps are reported `cached`, no check runs and `compile` does not run

#### Scenario: an edit under a content glob reruns that step {#gates/FR-030/S2}
- **GIVEN** the green run of S1
- **WHEN** one file under `lib/` changes and precommit runs
- **THEN** the step reading `lib/**` runs, and the step on `test/**` and the path-only step are reported `cached`

#### Scenario: a path-only glob reruns on a new or removed file {#gates/FR-030/S3}
- **GIVEN** the green run of S1
- **WHEN** a file is added under `lib/`, and then a file is removed, each time with precommit run after it
- **THEN** the path-only step runs both times, and does not run when only the content of an existing file changes

#### Scenario: a whole-tree step reruns on any change {#gates/FR-030/S4}
- **GIVEN** a step with `tree: "reads every text file"` that passed
- **WHEN** one line of `tasks.md` changes and precommit runs
- **THEN** the step runs

#### Scenario: a reads declaration leaves the diff plan alone {#gates/FR-030/S5}
- **GIVEN** a step with a `scope:` whose planner skips it for a diff that touches only `docs/`, and `reads:` over `lib/**`
- **WHEN** a lane's diff touches only `docs/` and precommit runs
- **THEN** the step is reported unaffected by the diff, as it is without `reads:`

### Requirement: `gates/FR-031` - the eight whole-tree steps of the Lagrange gate key on their own inputs

In the Lagrange gate, `boundary.packages`, `sobelow`, `gate_answers` and `quarantine` SHALL key on the package code and tests each reads, `task_ledger` on the `tasks.md` files of the changes and their metadata, `prompt_names` and `dead_paths` on the content of the files each reads and the paths alone of the files each only looks for, and `text` on the whole tree with its reason. A commit that changes only `tasks.md` files SHALL therefore run `task_ledger` and `text` and report the other six `cached`. Each declaration SHALL name every file its check opens; a file it leaves out is a key miss (`testing/FR-1187`).

#### Scenario: a tick reaches two of the eight {#gates/FR-031/S1}
- **GIVEN** two fixture trees that differ in one line of `openspec/changes/a/tasks.md`, and the eight steps as `Ops.Gates` declares them
- **WHEN** the input key of each step is computed on both trees
- **THEN** the keys of `task_ledger` and `text` differ and the six others are equal

#### Scenario: a code edit reaches the code readers {#gates/FR-031/S2}
- **GIVEN** two fixture trees that differ in one line of `packages/p/lib/p/a.ex`
- **WHEN** the eight keys are computed on both
- **THEN** the keys of `boundary.packages`, `sobelow`, `gate_answers` and `text` differ and those of `quarantine`, `task_ledger`, `prompt_names` and `dead_paths` are equal

#### Scenario: a test edit leaves sobelow alone {#gates/FR-031/S3}
- **GIVEN** two fixture trees that differ in one line of `packages/p/test/p/a_test.exs`
- **WHEN** the eight keys are computed on both
- **THEN** the keys of `boundary.packages`, `quarantine`, `gate_answers` and `text` differ and the key of `sobelow` is equal

#### Scenario: a new file reaches the path readers {#gates/FR-031/S4}
- **GIVEN** two fixture trees, the second with one more file under `packages/p/lib/`
- **WHEN** the eight keys are computed on both
- **THEN** the keys of `dead_paths` and `prompt_names` differ

### Requirement: `gates/FR-032` - a step that declares no input key fails the table check

When a project names a baseline under `step_inputs:` in `.gatehouse.exs`, `mix gates.check` SHALL fail a precommit step other than `compile` and a suite step that declares none of `paths:`, `reads:` and `tree:`, naming the step and the baseline row to add, unless the baseline holds a row for it. It SHALL also fail a baseline row for a step that does not exist or that declares an input key, a `tree:` whose reason is blank, and a `tree:` declared beside `paths:` or `reads:`. A project that names no baseline SHALL see none of these failures.

#### Scenario: a new undeclared step fails {#gates/FR-032/S1}
- **GIVEN** a project with a baseline and a precommit step that declares no input key and has no row
- **WHEN** `mix gates.check` runs
- **THEN** it fails naming the step and the row to add

#### Scenario: a baseline row holds the step {#gates/FR-032/S2}
- **GIVEN** the project of S1 with a row for the step
- **WHEN** `mix gates.check` runs
- **THEN** it passes

#### Scenario: a stale row fails {#gates/FR-032/S3}
- **GIVEN** the project of S2 after the step gains `paths:`
- **WHEN** `mix gates.check` runs
- **THEN** it fails naming the row to remove

#### Scenario: a blank whole-tree reason fails {#gates/FR-032/S4}
- **GIVEN** a step with `tree: ""`
- **WHEN** `mix gates.check` runs
- **THEN** it fails naming the step

#### Scenario: a project with no baseline is not asked {#gates/FR-032/S5}
- **GIVEN** a project with a step that declares no input key and no `step_inputs:` section
- **WHEN** `mix gates.check` runs
- **THEN** it reports nothing about the step

### Requirement: `gates/FR-033` - a step that timed out on the application controller runs once more

A gate step that ends with an exit on a timed-out call to `:application_controller` SHALL run once more before it is judged; a second such end, and any other end, SHALL be the step's own. The gate SHALL print that it ran the step again and name the call, and SHALL record the rerun in the step's catch-ledger row so the rerun rate can be read.

#### Scenario: a slow controller costs one rerun {#gates/FR-033/S1}
- **GIVEN** a step whose first run exits with a timed-out `GenServer.call` to `:application_controller` and whose second run passes
- **WHEN** the gate runs it
- **THEN** the step passes and the run prints that it ran the step again
- **AND** the step's ledger row records one rerun

#### Scenario: two timeouts fail the step {#gates/FR-033/S2}
- **GIVEN** a step whose two runs both end that way
- **WHEN** the gate runs it
- **THEN** the step fails with the message of the second run

#### Scenario: another timeout is not rerun {#gates/FR-033/S3}
- **GIVEN** a step that exits on a timed-out call to another process
- **WHEN** the gate runs it
- **THEN** the step runs once and fails

### Requirement: `gates/FR-034` - the registries facts of a file are served from a cloned build

A source scan declared portable, whose result is a function of the file's bytes alone, SHALL be cached under the content hash of the file in a cache file whose name holds no checkout root, so that a `_build` cloned into another checkout serves it. The per-file facts of the registries step SHALL be such a scan. Every other scan keeps its per-root cache (`verification/FR-902`), and an entry whose content no file holds SHALL be dropped at the next save.

#### Scenario: a clone parses nothing {#gates/FR-034/S1}
- **GIVEN** a populated cache in a first checkout, and its `_build` cloned into a second checkout at another path with the same files
- **WHEN** the registries rows are computed in the second checkout
- **THEN** no file is parsed

#### Scenario: an edited file is parsed alone {#gates/FR-034/S2}
- **GIVEN** the clone of S1
- **WHEN** one file changes and the rows are computed
- **THEN** that file alone is parsed

#### Scenario: a non-portable scan stays per root {#gates/FR-034/S3}
- **GIVEN** the clone of S1 and a scan not declared portable
- **WHEN** that scan runs in the second checkout
- **THEN** it reads none of the first checkout's entries

#### Scenario: stale content is dropped {#gates/FR-034/S4}
- **GIVEN** a cache holding the entry of a file's earlier content
- **WHEN** the scan runs on the changed file and saves
- **THEN** the earlier entry is gone
