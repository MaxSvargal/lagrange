## ADDED Requirements

### Requirement: `coding-loop/FR-12490` - a slot's hex packages meet its lock before a turn and before its check

Before a turn and before the check of a turn the runner SHALL bring each hex package under the slot's `deps/` to the version its `mix.lock` names, as `coding-loop/FR-2241` does for git dependencies: from a local checkout that holds that version, else by the refetch. A package copied from a local checkout SHALL replace the old one whole and SHALL be built again.

#### Scenario: a local source holds the version {#coding-loop/FR-12490/S1}
- **GIVEN** a slot whose lock names a newer version of a package than its `deps/`, and two local checkouts, one of them at that version
- **WHEN** the slot's dependencies are synced
- **THEN** the package comes from the checkout at that version, no file of the old one stays, and nothing is refetched

#### Scenario: no local source holds the version {#coding-loop/FR-12490/S2}
- **GIVEN** a slot whose lock names a version no local checkout holds
- **WHEN** the slot's dependencies are synced
- **THEN** the refetch runs, and a package it leaves off the lock is named in the error

#### Scenario: a turn that moves the lock {#coding-loop/FR-12490/S3}
- **GIVEN** a turn that raises a dependency in `mix.lock`
- **WHEN** the runner checks the turn
- **THEN** the check runs with the dependency at the new lock

### Requirement: `coding-loop/FR-12491` - a guard that did not run is no verdict

A commit guard whose findings all say it was skipped because a step it needs failed SHALL be reported as unread: it SHALL NOT block the task and SHALL NOT make the check gaming. A guard with any other finding SHALL block as before.

#### Scenario: the guard's prerequisite failed {#coding-loop/FR-12491/S1}
- **GIVEN** a `readonly` guard that answers only that it was skipped for a failed `deps_own`
- **WHEN** the guards of a task are read
- **THEN** the check passes, is not gaming and names `readonly` as unread, while a guard with a finding of its own beside the skip still blocks as gaming
