## ADDED Requirements

### Requirement: `testing/FR-1023` — the id allocator reads unlanded lanes

The next-id allocator SHALL count as taken every requirement id declared in a spec heading on the tip of each local or remote lane branch that `main` does not hold, as well as the ids it counts today. When the highest taken id comes from a lane other than the checkout's own branch, it SHALL name that lane.

#### Scenario: an id on an unlanded lane {#testing/FR-1023/S1}
- **GIVEN** the checkout's highest testing id is `testing/FR-1001` and unlanded `lane/guest-roles` declares `testing/FR-1008`
- **WHEN** `mix openspec.id.next testing` runs
- **THEN** it answers `testing/FR-1009` and names `lane/guest-roles`

#### Scenario: an id on a remote lane only {#testing/FR-1023/S2}
- **GIVEN** `origin/lane/gates` declares an id that no local branch holds
- **WHEN** `mix openspec.id.next` runs for that id's namespace
- **THEN** its answer is above that id

#### Scenario: no lane branches {#testing/FR-1023/S3}
- **GIVEN** a repository with no lane branch
- **WHEN** `mix openspec.id.next` runs
- **THEN** it answers what it answers today

### Requirement: `testing/FR-1026` — `mix lagrange.lanes` reports each unlanded lane's drift

`mix lagrange.lanes` SHALL print one row per unlanded lane with its age, its commits ahead of and behind `main`, the count of paths that conflict when merged with `main`, and the OpenSpec changes the lane holds that `main` lacks. A lane whose tip is more than a day old SHALL be flagged. Lanes `main` already holds SHALL be counted, with their delete commands printed. The command SHALL change no ref, index or worktree file, and SHALL exit 0.

#### Scenario: a lane that drifted {#testing/FR-1026/S1}
- **GIVEN** a lane 18 commits ahead of `main`, 302 behind, conflicting in 10 paths, with a tip three days old
- **WHEN** `mix lagrange.lanes` runs
- **THEN** its row shows 18, 302 and 10 and is flagged stale

#### Scenario: a fresh lane {#testing/FR-1026/S2}
- **GIVEN** a lane whose tip is two hours old
- **WHEN** `mix lagrange.lanes` runs
- **THEN** its row is not flagged

#### Scenario: a change only one lane holds {#testing/FR-1026/S3}
- **GIVEN** `openspec/changes/harden-the-shared-host` exists only on `lane/guest-roles`
- **WHEN** `mix lagrange.lanes` runs
- **THEN** that lane's row names `harden-the-shared-host`

#### Scenario: landed lanes {#testing/FR-1026/S4}
- **GIVEN** three lanes whose tips `main` holds
- **WHEN** `mix lagrange.lanes` runs
- **THEN** none has a row, the summary counts three and prints a `git branch -d` line for each, and all three branches still exist

#### Scenario: the report writes nothing {#testing/FR-1026/S5}
- **WHEN** `mix lagrange.lanes` runs over a lane that conflicts with `main`
- **THEN** every ref, the index and every worktree file are as before, and the exit status is 0
