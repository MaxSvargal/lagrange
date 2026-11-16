## ADDED Requirements

### Requirement: `coding-loop/FR-494` - a restore moves aside the leftovers it would overwrite

Before a restore puts the diff kept under a run's ref back on the worktree,
as an answer (`coding-loop/FR-005`) or an overflow continue does, the loop
SHALL find the untracked files of the worktree that the ref's diff adds. A
file whose content equals the ref's copy SHALL be removed. Any other such
file SHALL be moved, with its relative path, into a kept directory under the
loop's state, and the restore SHALL go on. Each move or removal SHALL be
named, with its path and where it went, in one event of the run's log and in
the run's status. The restore SHALL fail, and the answer exit 1, only when a
move itself fails, naming the path and the reason. A restore SHALL never
fail because of an untracked file.

#### Scenario: a different leftover is moved {#coding-loop/FR-494/S1}
- **GIVEN** a parked run whose kept ref adds `test/a_test.exs` and a worktree holding an untracked `test/a_test.exs` with other content
- **WHEN** the run is answered with continue
- **THEN** the old file is in the kept directory at `test/a_test.exs`, the worktree holds the ref's copy, the answer exits 0, and the log and status name the move

#### Scenario: an identical leftover is removed {#coding-loop/FR-494/S2}
- **GIVEN** the same ref and an untracked `test/a_test.exs` with the ref's content
- **WHEN** the run is answered
- **THEN** the file is removed, nothing is kept, and the log names the removal

#### Scenario: a failed move is the only refusal {#coding-loop/FR-494/S3}
- **GIVEN** a leftover and a kept directory that cannot be written
- **WHEN** the run is answered
- **THEN** the answer exits 1 naming the path and the reason, the worktree is as before, and the ref is intact

#### Scenario: an overflow continue meets a leftover {#coding-loop/FR-494/S4}
- **GIVEN** an overflowed task whose kept ref adds a file that is untracked in the worktree
- **WHEN** the loop continues the task
- **THEN** the leftover is moved, the run goes on, and it does not die at the restore
