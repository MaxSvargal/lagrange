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

### Requirement: `testing/FR-1026` — `mix gatehouse.branches` reports each unlanded lane's drift

`mix gatehouse.branches` SHALL print one row per unlanded lane with its age, its commits ahead of and behind `main`, the count of paths that conflict when merged with `main`, and the OpenSpec changes the lane holds that `main` lacks. A lane whose tip is more than a day old SHALL be flagged. Lanes `main` already holds SHALL be counted, with their delete commands printed. Its last line SHALL name `mix lagrange.lanes` for the lane worktrees. The command SHALL change no ref, index or worktree file, and SHALL exit 0.

#### Scenario: a lane that drifted {#testing/FR-1026/S1}
- **GIVEN** a lane 18 commits ahead of `main`, 302 behind, conflicting in 10 paths, with a tip three days old
- **WHEN** `mix gatehouse.branches` runs
- **THEN** its row shows 18, 302 and 10 and is flagged stale

#### Scenario: a fresh lane {#testing/FR-1026/S2}
- **GIVEN** a lane whose tip is two hours old
- **WHEN** `mix gatehouse.branches` runs
- **THEN** its row is not flagged

#### Scenario: a change only one lane holds {#testing/FR-1026/S3}
- **GIVEN** `openspec/changes/harden-the-shared-host` exists only on `lane/guest-roles`
- **WHEN** `mix gatehouse.branches` runs
- **THEN** that lane's row names `harden-the-shared-host`

#### Scenario: landed lanes {#testing/FR-1026/S4}
- **GIVEN** three lanes whose tips `main` holds
- **WHEN** `mix gatehouse.branches` runs
- **THEN** none has a row, the summary counts three and prints a `git branch -d` line for each, and all three branches still exist

#### Scenario: the report writes nothing {#testing/FR-1026/S5}
- **WHEN** `mix gatehouse.branches` runs over a lane that conflicts with `main`
- **THEN** every ref, the index and every worktree file are as before, and the exit status is 0

### Requirement: `testing/FR-1027` — `mix lagrange.land` lands each lane alone from a clean landing worktree

`mix lagrange.land LANE...` SHALL land the named lanes one at a time, in the order given, each merged with `--no-ff` onto the remote `main` as it stands after the lanes before it. Before each lane it SHALL return its landing worktree to the remote `main` with no merge in progress, no tracked change and no untracked file outside ignored paths, whatever a crashed run left. A lane the remote `main` already holds SHALL be reported as already landed and changed nothing. A conflict only in files the gate's generated table registers SHALL be resolved by running each file's writer. Any other conflict SHALL refuse that lane and name its paths. A lane that conflicts or fails its gate SHALL NOT stop the lanes after it.

#### Scenario: a failing lane in the middle {#testing/FR-1027/S1}
- **GIVEN** three lanes, where the second fails its gate
- **WHEN** `mix lagrange.land` runs with all three
- **THEN** the first and third land, the second does not, and the remote `main` holds no commit of the second

#### Scenario: a rerun after a crash {#testing/FR-1027/S2}
- **GIVEN** a landing worktree left mid-merge with conflict markers and an untracked file
- **WHEN** `mix lagrange.land` runs again
- **THEN** it starts the lane from the remote `main` with no merge in progress, and the worktree's `deps` and `_build` are kept

#### Scenario: a lane already landed {#testing/FR-1027/S3}
- **GIVEN** a lane whose tip the remote `main` holds, because a run crashed after its push
- **WHEN** `mix lagrange.land` runs with it
- **THEN** it reports the lane as already landed and pushes nothing

#### Scenario: a conflict in a generated file {#testing/FR-1027/S4}
- **GIVEN** a lane whose merge conflicts only in `openspec/specs/obligations.lock` and `openspec/changes/archive/INDEX.tsv`
- **WHEN** `mix lagrange.land` lands it
- **THEN** both files are what their writers produce on the merged tree, and the lane goes on to its gate

#### Scenario: a real conflict {#testing/FR-1027/S5}
- **GIVEN** a lane whose merge conflicts in `ops/lib/canary.ex` and in `openspec/specs/obligations.lock`
- **WHEN** `mix lagrange.land` lands it
- **THEN** the lane is refused naming both paths, no merge commit is made, and the next lane starts from a clean worktree

### Requirement: `testing/FR-1028` — a landing runs the push gate itself, inside the machine's turn

For each lane, `mix lagrange.land` SHALL hold the machine's heavy-run lock (`testing/FR-935`) from its first gate step until its push ends. It SHALL run the push gate in the landing worktree before it pushes, and SHALL push only a commit the push gate passed on a clean tree. Under the landing, the push gate SHALL end at its first failed step, and its test step SHALL end at its first failed test partition, naming it. The steps it runs and their order SHALL come from the gate list, not from a list the landing holds.

#### Scenario: another heavy run holds the lock {#testing/FR-1028/S1}
- **GIVEN** a `mix prepush` in another checkout holds the machine's lock
- **WHEN** `mix lagrange.land` reaches a lane's gate
- **THEN** it waits, printing the holder, and runs no gate step until the lock frees

#### Scenario: the hook after a landing's gate {#testing/FR-1028/S2}
- **GIVEN** the push gate passed on the merged commit in the landing worktree
- **WHEN** the landing pushes and the pre-push hook runs
- **THEN** the hook starts no test step, and the lock is not taken a second time

#### Scenario: a failing test partition {#testing/FR-1028/S3}
- **GIVEN** a lane whose merged tree fails one test in the `ops` partition while a Docker tier partition is still running
- **WHEN** the landing's push gate runs
- **THEN** the gate ends once that partition's retry fails, the running partitions stop, and the lane's verdict names `affected` and `ops`

#### Scenario: a step added to the gate list {#testing/FR-1028/S4}
- **WHEN** a static step joins the push gate list
- **THEN** the next landing runs it before any test step, with no change to the landing

### Requirement: `testing/FR-1029` — a landing ends with one verdict line, and updates the local `main` only after the remote holds it

`mix lagrange.land` SHALL end its output with one line giving its exit code, what the code means and each lane's outcome. The exit code SHALL be 0 when the remote `main` holds every named lane, 1 when at least one lane was refused by a conflict, a gate step or a rejected push, and 2 when no lane was tried. It SHALL fast-forward the checkout that has `main` checked out only after the remote `main` holds a commit this run pushed, and only when that checkout is clean. Otherwise it SHALL leave it and say why.

#### Scenario: the verdict under a pipe {#testing/FR-1029/S1}
- **WHEN** `mix lagrange.land lane/a lane/b | tail -1` runs, and `lane/b` conflicts
- **THEN** the printed line reads exit 1, says a lane was refused, and names `lane/a` landed and `lane/b` refused by a conflict

#### Scenario: a push the remote rejects {#testing/FR-1029/S2}
- **GIVEN** the remote `main` moves after a lane's gate passed
- **WHEN** the landing pushes and the remote rejects the push
- **THEN** the local `main` is unchanged, and the lane is retried once from the new remote `main`

#### Scenario: a dirty local main {#testing/FR-1029/S3}
- **GIVEN** a lane landed and the checkout on `main` holds an uncommitted change
- **WHEN** the landing ends
- **THEN** that checkout is unchanged, and the verdict line says it was not fast-forwarded and why

#### Scenario: no lane tried {#testing/FR-1029/S4}
- **GIVEN** the remote cannot be fetched
- **WHEN** `mix lagrange.land lane/a` runs
- **THEN** it exits 2, and the verdict line names the fetch
