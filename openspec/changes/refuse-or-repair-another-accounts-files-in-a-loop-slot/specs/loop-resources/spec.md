## ADDED Requirements

### Requirement: `coding-loop/FR-1599` - a slot with another account's files is repaired or refused by name

When the loop prepares a slot, every file of the slot outside `deps/` and `_build/` that the running account does not own SHALL be removed when the account can remove it, and SHALL be reported as repaired. A file it cannot remove SHALL end the prepare with an error that names the path and its owner, and the loop's recorded failure SHALL carry that text.

#### Scenario: a removable foreign file is repaired {#coding-loop/FR-1599/S1}
- **GIVEN** a slot with an ignored file owned by another uid in a directory the account owns
- **WHEN** the slot is prepared
- **THEN** the file is gone and the prepare reports it as repaired

#### Scenario: an unremovable foreign file is named {#coding-loop/FR-1599/S2}
- **GIVEN** a slot with a file of another uid in a directory the account cannot write
- **WHEN** the slot is prepared
- **THEN** the prepare returns an error naming that path and its owner

### Requirement: `coding-loop/FR-1979` - a turn run as a pool account copies none of the slot's deps tree

A coder turn run as a pool account in a slot (`coding-loop/FR-240`) SHALL use the slot's `deps/` as the pool's one tree, in place: it SHALL copy, move and re-own no file there, whoever owns it, and the worktree's group gives every pool account read and write on it (`coding-loop/FR-514`). Files under `_build/` SHALL stay as they are: the turn builds in its own root (`deployment/FR-494`).

#### Scenario: another account's deps and build files stay the same files {#coding-loop/FR-1979/S1}
- **GIVEN** a slot whose `deps/lagrange/.fetch` and `_build/test/lib/app/ebin/a.beam` another account owns, and a file of `_build/as-dev2`
- **WHEN** a turn runs as `dev2`
- **THEN** each of the three is the same file as before, with the same content
