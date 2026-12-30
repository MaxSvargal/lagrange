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
taking a heavy-run seat (`testing/FR-935`) for a finish gate that runs on
this machine, until no entry is left to land, and then release the lock.
An entry that lands SHALL leave the queue with its merge sha in the land
log; an entry whose step fails SHALL be logged with the step and its
finding and handled by `coding-loop/FR-10394`. `mix gatehouse.land status` SHALL print the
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

#### Scenario: enqueue twice {#coding-loop/FR-155/S5}
- **GIVEN** A and B queued, and A's lane commits once more
- **WHEN** `mix gatehouse.land enqueue` runs in A's lane
- **THEN** the queue holds A then B, and A's entry names the new head

#### Scenario: the runner uses it {#coding-loop/FR-155/S6}
- **GIVEN** the loop runner with a finished change and a lane entry queued before it
- **WHEN** the runner lands the change
- **THEN** the change's branch is enqueued after the lane's entry and lands after it
