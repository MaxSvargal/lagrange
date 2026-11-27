## MODIFIED Requirements

### Requirement: `testing/FR-1186` - a step's pass is reused on the content of the paths it reads

A gate step that declares `paths:` SHALL have a content key: a hash over the sorted relative paths and blob ids of the files its globs match in the tree being judged (`testing/FR-1343`) and of `.gatehouse.exs` and the `tests:` globals, the step's name, its `inputs` string (`nil` gives no key), and the build of its check. When such a step passes or warns, its key SHALL be recorded in the pass store under the repository's git common directory, with the warning text if there is one. A run in any worktree of the repository SHALL report the step as `cached` (`testing/FR-1343`), keeping that warning, when its key has a recorded entry and the worktree ledger of `verification/FR-069` does not already skip it. A failure, an `:environment` end and an interrupted run SHALL record no key. `--all` SHALL neither read nor skip on a key.

#### Scenario: a land tree reuses a lane's pass {#testing/FR-1186/S1}
- **GIVEN** two worktrees of one fixture repository, and a step with `paths: ["docs/**/*.md"]` that passed in the first
- **WHEN** the second worktree holds the same `docs/` contents and a different `lib/`, and the gate runs there
- **THEN** the step is reported `cached` and its check does not run

#### Scenario: a changed matched file reruns the step {#testing/FR-1186/S2}
- **GIVEN** the state of S1
- **WHEN** one file under `docs/` changes in the second worktree and the gate runs
- **THEN** the step runs

#### Scenario: a changed check or input reruns the step {#testing/FR-1186/S3}
- **GIVEN** the state of S1
- **WHEN** the step's `inputs` string changes, or its check module is rebuilt with other code, and the gate runs
- **THEN** the step runs

#### Scenario: a failure and a full run record nothing {#testing/FR-1186/S4}
- **GIVEN** a step with `paths:` that fails
- **WHEN** the gate runs twice on the same files, then once with `--all` after the step is fixed
- **THEN** the step runs all three times and the store holds no key for it

#### Scenario: a precommit reuses a key {#testing/FR-1186/S5}
- **GIVEN** a lane whose diff against the base reaches a step with `paths: ["docs/**/*.md"]`, and a key recorded for the current `docs/` contents
- **WHEN** a commit changes only `lib/` and `mix precommit` runs
- **THEN** the step is reported `cached` and its check does not run, and a precommit that runs it records its key

## ADDED Requirements

### Requirement: `testing/FR-1343` - every precommit step is reused on its input key

Each step of `precommit` other than `compile` SHALL have an input key:
a hash over the step's name, the build of its check (as in
`testing/FR-1186`), the project's `.gatehouse.exs` and `tests:` globals,
`GATEHOUSE_ACTOR` when the step declares `actor: true`, the step's
`inputs` string, the base commit when the step is scoped by the diff
(`scope:` or `plan:`), and the sorted paths and blob ids, read from the tree
being judged, of the files its `paths:` globs match. A step that declares no
`paths:` SHALL be keyed on every path of that tree. A step whose `inputs`
function returns `nil` SHALL have no key. When a step's key holds a recorded
pass in the store of `testing/FR-1186`, the run SHALL report the step as
`cached`, keeping the recorded warning, and SHALL NOT run its check; the
summary SHALL print `cached` and the first 12 characters of the key, and the
catch ledger SHALL get a row with status `cached` and 0 seconds. A step that
passes or warns SHALL record its key; a failure, an `environment` end and an
interrupted run SHALL record none. A key store or entry that cannot be read
SHALL count as no entry. `compile` SHALL run when a step that needs it runs,
and SHALL NOT run when every step that needs it is cached or unaffected.
`--all` SHALL neither read nor skip on a key. `mix gates.check` SHALL fail
on a step whose check module or run function's module calls
`Gatehouse.Actor` and that does not declare `actor: true`.

#### Scenario: a tasks.md tick runs only the steps that read it {#testing/FR-1343/S1}
- **GIVEN** a fixture repository whose precommit has `compile`, a step with `paths: ["lib/**"]` that needs `compile`, a step with `paths: ["openspec/**"]`, and a step with no `paths:`, and a green run on its tree
- **WHEN** one line of `openspec/changes/a/tasks.md` changes and precommit runs
- **THEN** the `openspec/**` step and the step with no `paths:` run, the `lib/**` step is reported `cached`, and `compile` does not run

#### Scenario: a rerun with nothing changed runs no check {#testing/FR-1343/S2}
- **GIVEN** the green run of S1
- **WHEN** precommit runs again, with no `--all`, in a second worktree of the same repository at the same tree
- **THEN** every step is reported `cached` or skipped by `testing/FR-1113`, and no step's check runs

#### Scenario: a changed input reruns the step {#testing/FR-1343/S3}
- **GIVEN** the green run of S1
- **WHEN** a file under `lib/` changes, or the step's check module is rebuilt with other code, or the base commit of a step with `scope:` moves, and precommit runs
- **THEN** that step runs

#### Scenario: an unreadable store runs every step {#testing/FR-1343/S4}
- **GIVEN** the green run of S1
- **WHEN** the key store directory is made unreadable and precommit runs
- **THEN** every step runs and the run passes

#### Scenario: a cached step is a ledger row {#testing/FR-1343/S5}
- **GIVEN** the run of S1 after the tick
- **WHEN** the catch ledger is read
- **THEN** it holds a `cached` row with 0 seconds for the `lib/**` step and no row for it with any other status from that run

#### Scenario: a failure records no key {#testing/FR-1343/S6}
- **GIVEN** a step with no `paths:` that fails
- **WHEN** precommit runs twice on the same tree
- **THEN** the step runs both times and the store holds no key for it

#### Scenario: an actor-judged step is keyed per actor {#testing/FR-1343/S7}
- **GIVEN** a step declaring `actor: true` that passed with no `GATEHOUSE_ACTOR`, and a step whose check module calls `Gatehouse.Actor` with no `actor: true`
- **WHEN** precommit runs with `GATEHOUSE_ACTOR=agent` on the same tree, and `mix gates.check` runs
- **THEN** the first step runs, and `mix gates.check` fails naming the second

### Requirement: `testing/FR-1345` - prepush and the hand-back reuse step passes

`mix prepush` and the whole-tree checks of `mix gatehouse.handback` SHALL
look up the input key of `testing/FR-1343` for each of their steps, computed
from the tree they judge and their own scope, and SHALL report a step whose
key holds a pass as `cached`, as precommit does. A step whose scope differs
between the gates (a diff-scoped precommit step and its whole-tree prepush
twin) SHALL have a different key in each, so a pass under one scope is never
reused under the other. A step that runs records its key as in precommit.

#### Scenario: prepush reuses a precommit pass {#testing/FR-1345/S1}
- **GIVEN** a fixture repository whose precommit and prepush both list a step with `paths: ["docs/**"]` and no `scope:`, and a green precommit on its tree
- **WHEN** `mix prepush` runs on the same tree
- **THEN** the step is reported `cached` and its check does not run

#### Scenario: a diff-scoped pass is not a whole-tree pass {#testing/FR-1345/S2}
- **GIVEN** a step with `scope:` that passed in precommit on the diff, while a file outside the diff breaks it
- **WHEN** `mix prepush` runs the step's whole-tree twin
- **THEN** the step runs and fails

#### Scenario: the hand-back's merge tree reuses the lane's pass {#testing/FR-1345/S3}
- **GIVEN** a lane whose precommit passed a step with `paths: ["docs/**"]`, and a base that gained commits outside `docs/`
- **WHEN** `mix gatehouse.handback` judges the merged tree
- **THEN** the step is reported `cached` there
