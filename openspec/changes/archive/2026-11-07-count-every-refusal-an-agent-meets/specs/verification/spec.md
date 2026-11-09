## ADDED Requirements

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
- **WHEN** a commit is refused by the `commit-msg` hook for a placeholder subject
- **THEN** the friction ledger gains one row with source `commit-msg`, branch `lane` and the head commit, and the row does not contain the subject

#### Scenario: an approve refusal is recorded {#verification/FR-1106/S2}
- **GIVEN** a fixture tree with an in-progress change
- **WHEN** `mix gatehouse.openspec.approve` refuses it
- **THEN** the friction ledger gains one row with source `approve` and the refusal's key

#### Scenario: an unwritable ledger changes nothing {#verification/FR-1106/S3}
- **GIVEN** the fixture of S1 with the ledger's directory not writable
- **WHEN** the commit of S1 is attempted
- **THEN** it is refused with the same output and exit status as with a writable ledger

### Requirement: `verification/FR-1107` - a report lists the top causes of friction

`mix gatehouse.report --friction` SHALL read the friction ledger and the
`failed` rows of the catch ledger within a window, 7 days unless
`--since DAYS` says otherwise, and print one line per key: its count,
the number of distinct branches, the number of repeats on the same head
and the fix line, ordered by count and then repeats. With `--transcripts
DIR` it SHALL also count the error results in the session files under
DIR that match a row of a fixed pattern table, and print each pattern's
count, zero included. It SHALL change no gate and no ledger.

#### Scenario: causes ranked by count {#verification/FR-1107/S1}
- **GIVEN** a fixture friction ledger with five `commit-msg` rows on two branches, two of them on one head, and three `approve` rows, and a catch ledger with four failed `precommit/format` rows
- **WHEN** `mix gatehouse.report --friction` runs
- **THEN** it prints `commit-msg` first with count 5, 2 branches and 1 repeat, then `precommit/format` with 4, then `approve` with 3

#### Scenario: the window {#verification/FR-1107/S2}
- **GIVEN** the fixture of S1 with two more `approve` rows dated 10 days ago
- **WHEN** it runs without `--since`, then with `--since 14`
- **THEN** `approve` has count 3, then 5

#### Scenario: harness refusals from session files {#verification/FR-1107/S3}
- **GIVEN** a directory of fixture session files holding two refused edits of an unread file and one blocked `sleep`
- **WHEN** it runs with `--transcripts` naming that directory
- **THEN** it prints the edit pattern with 2, the `sleep` pattern with 1, every other pattern with 0, and no text from the session files
