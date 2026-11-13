## ADDED Requirements

### Requirement: `coding-loop/FR-401` - `mix gatehouse.branches` reports each unlanded lane's drift

`mix gatehouse.branches` SHALL print one row per unlanded `lane/*` branch,
local or remote, with its age, its commits ahead of and behind `main`, the
count of paths that conflict when merged with `main`, and the OpenSpec
changes the branch holds that `main` lacks. A branch whose tip is more than
a day old SHALL be flagged. Branches `main` already holds SHALL be counted,
with their delete commands printed. Its last line SHALL name `mix
lagrange.lanes` for the lane worktrees. The command SHALL change no ref,
index or worktree file, and SHALL exit 0.

#### Scenario: a lane that drifted {#coding-loop/FR-401/S1}
- **GIVEN** a lane 18 commits ahead of `main`, 302 behind, conflicting in 10 paths, with a tip three days old
- **WHEN** `mix gatehouse.branches` runs
- **THEN** its row shows 18, 302 and 10 and is flagged stale

#### Scenario: a fresh lane {#coding-loop/FR-401/S2}
- **GIVEN** a lane whose tip is two hours old
- **WHEN** `mix gatehouse.branches` runs
- **THEN** its row is not flagged

#### Scenario: a change only one lane holds {#coding-loop/FR-401/S3}
- **GIVEN** `openspec/changes/harden-the-shared-host` exists only on `lane/guest-roles`
- **WHEN** `mix gatehouse.branches` runs
- **THEN** that lane's row names `harden-the-shared-host`

#### Scenario: landed lanes {#coding-loop/FR-401/S4}
- **GIVEN** three lanes whose tips `main` holds
- **WHEN** `mix gatehouse.branches` runs
- **THEN** none has a row, the summary counts three and prints a `git branch -d` line for each, and all three branches still exist

#### Scenario: the report writes nothing {#coding-loop/FR-401/S5}
- **WHEN** `mix gatehouse.branches` runs over a lane that conflicts with `main`
- **THEN** every ref, the index and every worktree file are as before, and the exit status is 0
