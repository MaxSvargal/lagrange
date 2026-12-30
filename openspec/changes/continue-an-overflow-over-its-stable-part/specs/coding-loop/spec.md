## ADDED Requirements

### Requirement: `coding-loop/FR-12471` - a continued overflow keeps the committed side of a conflict

When the runner goes on with an overflowed task in a fresh session and the kept diff conflicts with the stable part it committed, the runner SHALL keep the committed side of each path in conflict, SHALL put the rest of the kept diff on the worktree, SHALL record the paths and the run's kept ref, and SHALL start the session. The conflict SHALL NOT end the run.

#### Scenario: the turn edited tasks.md beside its stable part {#coding-loop/FR-12471/S1}
- **GIVEN** a turn that overflows with an unfinished file, a stable file and a line of its own in `tasks.md`, and whose rest fits a session
- **WHEN** the runner commits the stable part and continues
- **THEN** the next session finds the unfinished file and the committed `tasks.md` with no conflict marker, a `split_kept_conflict` event names `tasks.md`, and no `crashed` event is recorded
