## ADDED Requirements

### Requirement: `verification/FR-1335` - a text rule may ratchet a per-file count

A `text: [forbid:]` rule of `verification/FR-1223` MAY set
`ratchet: true`. Such a rule SHALL count its findings per file and SHALL
fail only for a file whose count is above the count its ledger records,
naming the file, the recorded count and the new one. Its ledger SHALL be
declared through the check kernel's ledger metadata, and a lower count
SHALL lower the recorded one through the kernel's lowerer. A file with
no ledger row SHALL be held at zero.

#### Scenario: a growing file fails {#verification/FR-1335/S1}
- **GIVEN** a ratcheted rule whose ledger records `lib/a.ex 3`, and `lib/a.ex` now holds 4 matches
- **WHEN** the `text` check runs
- **THEN** it fails naming `lib/a.ex`, 3 and 4

#### Scenario: a shrinking file lowers its row {#verification/FR-1335/S2}
- **GIVEN** the ledger of S1 and `lib/a.ex` with 2 matches
- **WHEN** the `text` check runs and the lowerer runs
- **THEN** the check passes and the ledger records `lib/a.ex 2`

#### Scenario: a new file starts at zero {#verification/FR-1335/S3}
- **GIVEN** the ledger of S1 and a new `lib/b.ex` with 1 match
- **WHEN** the `text` check runs
- **THEN** it fails naming `lib/b.ex`, 0 and 1

### Requirement: `verification/FR-1336` - contract test paths come from one gatehouse_openspec helper

`Gatehouse.OpenSpec.ContractPaths.tests/2` SHALL return, for the
repository root and a list of change statuses, the test path of every
scenario of the archived contracts and of each change's `contract.yaml`
whose `.openspec.yaml` status is in the list, each path relative to its
app, without duplicates, read through the package's own contract and
metadata readers. `mix gatehouse.openspec.contract_paths --status S[,S]`
SHALL print the same list one path per line. The helper SHALL read no
environment variable.

#### Scenario: statuses choose the changes {#verification/FR-1336/S1}
- **GIVEN** a fixture with an archived contract, an `implemented` change and an `approved` change, each naming one test
- **WHEN** `tests(root, ["implemented"])` runs, then `tests(root, ["implemented", "approved"])`
- **THEN** the first returns the archived and implemented tests and the second adds the approved one

#### Scenario: the task prints the same list {#verification/FR-1336/S2}
- **GIVEN** the fixture of S1
- **WHEN** `mix gatehouse.openspec.contract_paths --status implemented` runs
- **THEN** it prints the two paths of S1's first call, one per line

#### Scenario: no environment switch {#verification/FR-1336/S3}
- **GIVEN** the fixture of S1 and an environment variable set to `all` under any name
- **WHEN** `tests(root, ["implemented"])` runs
- **THEN** it returns what S1's first call returned
