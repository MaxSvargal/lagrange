## ADDED Requirements

### Requirement: `testing/FR-1186` - a step's pass is reused on the content of the paths it reads

A gate step that declares `paths:` SHALL have a content key: a hash over the sorted relative paths and contents of the tracked and untracked files its globs match and of `.gatehouse.exs` and the `tests:` globals, the step's name, its `inputs` string (`nil` gives no key), and the build of its check. When such a step passes or warns, its key SHALL be recorded in the pass store under the repository's git common directory, with the warning text if there is one. A run in any worktree of the repository SHALL report the step as passed earlier, keeping that warning, when its key has a recorded entry and the worktree ledger of `verification/FR-069` does not already skip it. A failure, an `:environment` end and an interrupted run SHALL record no key. `--all` SHALL neither read nor skip on a key.

#### Scenario: a land tree reuses a lane's pass {#testing/FR-1186/S1}
- **GIVEN** two worktrees of one fixture repository, and a step with `paths: ["docs/**/*.md"]` that passed in the first
- **WHEN** the second worktree holds the same `docs/` contents and a different `lib/`, and the gate runs there
- **THEN** the step is reported as passed earlier on its key and its check does not run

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
- **THEN** the step is reported as passed earlier on its inputs and its check does not run, and a precommit that runs it records its key

### Requirement: `testing/FR-1187` - a full run that contradicts a recorded key drops it

When a `--all` run fails a step whose current content key has a recorded pass, the run SHALL print the step and the key as a key miss, SHALL remove the key, and SHALL begin the detail of the step's `failed` row in the catch ledger with `key miss`. The step's failure SHALL stand as it would without the key.

#### Scenario: a glob that leaves out a read file {#testing/FR-1187/S1}
- **GIVEN** a step with `paths: ["docs/*.md"]` whose check also reads `docs/index.txt`, and a recorded key for the current `docs/*.md` contents
- **WHEN** `docs/index.txt` is broken and the gate runs with `--all`
- **THEN** the step fails, the run prints a key miss naming it, the key is gone from the store and the step's `failed` row in the catch ledger begins with `key miss`
