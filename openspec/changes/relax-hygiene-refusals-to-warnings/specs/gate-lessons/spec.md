## MODIFIED Requirements

### Requirement: `verification/FR-1106` - each refusal outside a gate run is recorded

Each refusal of the `commit-msg` and `pre-commit` hooks, `mix
gatehouse.openspec.approve`, `mix gatehouse.openspec.status`, `mix
gatehouse.openspec.ids` and the gatehouse-openspec plugin's hooks SHALL
append one row to a friction ledger under the checkout's common git
directory, beside the catch ledger, that every worktree shares and
nothing commits. A row SHALL hold the time, the source, the refusal
key, the branch, the head commit and the fix line, and SHALL NOT hold
the refused command, message or file content. A failure to write the
row SHALL NOT change the refusal or its exit status.

#### Scenario: a refused commit is recorded {#verification/FR-1106/S1}
- **GIVEN** a fixture repository with the shipped hooks, on branch `lane`
- **WHEN** a commit is refused by the `commit-msg` hook for an `Approved-By:` line written by hand
- **THEN** the friction ledger gains one row with source `commit-msg`, branch `lane` and the head commit, and the row does not contain the subject

#### Scenario: an approve refusal is recorded {#verification/FR-1106/S2}
- **GIVEN** a fixture tree with an in-progress change
- **WHEN** `mix gatehouse.openspec.approve` refuses it
- **THEN** the friction ledger gains one row with source `approve` and the refusal's key

#### Scenario: an unwritable ledger changes nothing {#verification/FR-1106/S3}
- **GIVEN** the fixture of S1 with the ledger's directory not writable
- **WHEN** the commit of S1 is attempted
- **THEN** it is refused with the same output and exit status as with a writable ledger

