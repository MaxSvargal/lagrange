## ADDED Requirements

### Requirement: `testing/FR-1232` - the gates reap their own temporary worktrees

Before its first step, every gate entry point that creates temporary
worktrees SHALL remove the hand-back trial worktrees whose owner process
no longer exists and the shadow worktrees whose checkout is gone or that
were not used for 2 days, registered or not, and SHALL then prune the
checkout's worktree list. It SHALL NOT remove a temporary worktree whose
owner process exists.

#### Scenario: a trial left by a killed run {#testing/FR-1232/S1}
- **GIVEN** a registered `gatehouse-handback-<pid>-<n>` worktree whose pid does not exist
- **WHEN** a hand-back starts
- **THEN** the directory is gone and `git worktree list` does not name it

#### Scenario: a trial in use {#testing/FR-1232/S2}
- **GIVEN** a trial worktree whose pid is a live process
- **WHEN** another hand-back starts
- **THEN** the trial worktree stays

#### Scenario: an orphan shadow {#testing/FR-1232/S3}
- **GIVEN** an unregistered `gatehouse-shadow-<key>` directory 3 days old
- **WHEN** the gate worker starts
- **THEN** the directory is gone
