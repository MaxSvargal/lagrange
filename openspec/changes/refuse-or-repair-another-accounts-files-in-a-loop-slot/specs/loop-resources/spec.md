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

### Requirement: `coding-loop/FR-1979` - a turn run as a pool account owns the slot's deps files it meets

Before a coder turn runs as a pool account in a slot (`coding-loop/FR-240`), each file under `deps/` of the slot that another account owns SHALL become that account's own copy, with its content, mode and modification time kept, wherever its directory lets the account write. A file whose directory it cannot write SHALL stay as it is and the turn SHALL still run. Files the account already owns SHALL be left in place. Files under `_build/` SHALL stay as they are: the turn builds in its own root (`deployment/FR-494`), and a runner's build tree the turn took would be removed at the slot's next switch.

#### Scenario: another account's deps files become the turn's own, its build files stay {#coding-loop/FR-1979/S1}
- **GIVEN** a slot whose `deps/lagrange/.fetch` and `_build/test/lib/app/ebin/a.beam` another account owns, a file of `_build/as-dev2`, and a file of another account in a directory no account may write
- **WHEN** a turn runs as `dev2`
- **THEN** `.fetch` is a new file with the same content, mode and modification time, and `a.beam`, the `_build/as-dev2` file and the file in the closed directory are the same files as before
