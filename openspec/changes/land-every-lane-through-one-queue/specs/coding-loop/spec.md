## ADDED Requirements

### Requirement: `coding-loop/FR-155` - one lander per repository lands queued branches in order

`mix gatehouse.land enqueue BRANCH [--change CHANGE]`, or `mix
gatehouse.land enqueue` inside a lane, SHALL add an entry naming the
branch, its change, its head sha, the lane's path and the time to a queue
under the repository's common git directory (`git rev-parse
--git-common-dir`), so that every worktree of the repository reads one
queue; a branch already queued SHALL keep its place and get its head
updated. `mix gatehouse.land run` SHALL take the lander lock, a file in
the same place holding the lander's pid and process start time, created
only when absent; a lock whose pid is not alive or whose start time
differs SHALL be removed and taken. When a live lander holds the lock,
`run` SHALL print its pid and the queue's length and exit 0 at once. The
lander SHALL land the entries first in, first out, one at a time, by the
steps of `coding-loop/FR-032` and `lagrange-reviewer/references/landing.md`,
waiting for the heavy-run lock of `testing/FR-935` for the finish gate, until the queue is empty, and then release the lock. An
entry that lands SHALL leave the queue with its merge sha in the land
log; an entry whose step fails SHALL leave the queue as returned, with
the step and its first finding written to the lane's report
(`coding-loop/FR-153`). `mix gatehouse.land status` SHALL print the
lander, the queue in order and the last ten outcomes. The loop runner
SHALL land through the same queue.

#### Scenario: two orchestrators, one lander {#coding-loop/FR-155/S1}
- **GIVEN** a fixture repository with two lane worktrees, each green alone, and branches A and B enqueued in that order from different worktrees
- **WHEN** `mix gatehouse.land run` starts in one worktree and, while it lands A, `mix gatehouse.land run` starts in the other
- **THEN** the second exits 0 at once naming the first's pid, the base gains the merge of A and then the merge of B, and the queue is empty

#### Scenario: a dead lander's lock {#coding-loop/FR-155/S2}
- **GIVEN** a lock naming a pid that is not alive, and one queued entry
- **WHEN** `mix gatehouse.land run` runs
- **THEN** it takes the lock, lands the entry and removes the lock

#### Scenario: a reused pid {#coding-loop/FR-155/S3}
- **GIVEN** a lock naming the pid of a live process whose start time differs from the lock's
- **WHEN** `mix gatehouse.land run` runs
- **THEN** it treats the lock as stale and lands

#### Scenario: a returned entry {#coding-loop/FR-155/S4}
- **GIVEN** queued A whose trial merge fails one whole-tree check, and queued B after it
- **WHEN** the lander runs
- **THEN** A leaves the queue as returned, A's lane report names the step and the finding, the base does not gain A, and B lands

#### Scenario: enqueue twice {#coding-loop/FR-155/S5}
- **GIVEN** A and B queued, and A's lane commits once more
- **WHEN** `mix gatehouse.land enqueue` runs in A's lane
- **THEN** the queue holds A then B, and A's entry names the new head

#### Scenario: the runner uses it {#coding-loop/FR-155/S6}
- **GIVEN** the loop runner with a finished change and a lane entry queued before it
- **WHEN** the runner lands the change
- **THEN** the change's branch is enqueued after the lane's entry and lands after it

### Requirement: `coding-loop/FR-157` - a change whose tasks are all done is archived as it lands

Before it rebases an entry, the lander SHALL archive the entry's change
on the lane's branch by step 1 of the lane landing when every task in the
change's `tasks.md` is ticked on that branch and the change's
`blast_radius` is not `critical`, so that one merge carries the code and
the archive. A change with an open task SHALL land without an archive
and stay open. A `critical` change SHALL land without an archive and be
listed by `mix gatehouse.land status` as waiting for accept. `mix
gatehouse.land --archive-done [--dry-run]` SHALL archive, on the base
through the queue, each open change whose tasks are all ticked on the
base, whose review record holds a landed verdict and, for `critical`, the
person's accept (`coding-loop/FR-043`), and with `--dry-run` only list
them. An archive that `openspec archive` refuses SHALL return the entry
with the refusal as its finding.

#### Scenario: the last task lands with its archive {#coding-loop/FR-157/S1}
- **GIVEN** a queued lane of a `coupled` change whose tasks are all ticked
- **WHEN** the lander lands it
- **THEN** the merge's tree holds the change under `openspec/changes/archive/` and its delta in the living spec, and the change is no longer open

#### Scenario: an open task {#coding-loop/FR-157/S2}
- **GIVEN** a queued lane of a change with one task unticked
- **WHEN** the lander lands it
- **THEN** the merge holds the lane's code and the change is still open

#### Scenario: critical waits {#coding-loop/FR-157/S3}
- **GIVEN** a queued lane of a `critical` change whose tasks are all ticked
- **WHEN** the lander lands it, and then `mix gatehouse.land --archive-done` runs before and after the person's accept is recorded
- **THEN** the merge holds no archive, the first sweep archives nothing, and the second archives the change

#### Scenario: a refused archive {#coding-loop/FR-157/S4}
- **GIVEN** a queued lane whose change's delta modifies a requirement the living spec lacks
- **WHEN** the lander lands it
- **THEN** the entry is returned with `openspec archive`'s refusal, and the base is unchanged

#### Scenario: the sweep's dry run {#coding-loop/FR-157/S5}
- **GIVEN** two open changes with all tasks ticked on the base and landed review records, and one with an open task
- **WHEN** `mix gatehouse.land --archive-done --dry-run` runs
- **THEN** it lists the two and changes nothing
