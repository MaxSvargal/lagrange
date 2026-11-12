## ADDED Requirements

### Requirement: `coding-loop/FR-255` — landing fetches deps after a merge that changed a lock

After each merge into the landing tree, `mix lagrange.land` SHALL run
`mix deps.get` in the directory of every `mix.lock` that merge changed,
before the next gate, and SHALL run it for no merge that left every
`mix.lock` unchanged. A `mix deps.get` that fails SHALL stop the command
with its output, the directory and the fix, before any gate runs.

#### Scenario: a branch changed the lock {#coding-loop/FR-255/S1}
- **WHEN** a landed branch changes `mix.lock`
- **THEN** `mix deps.get` runs in the land tree before the first gate

#### Scenario: main changed the lock before the run {#coding-loop/FR-255/S2}
- **WHEN** `origin/main` changed `mix.lock` before `mix lagrange.land` runs
- **THEN** `mix deps.get` runs before the first gate

#### Scenario: main changed the lock during the gates {#coding-loop/FR-255/S3}
- **WHEN** `origin/main` changes `mix.lock` while the gates run
- **THEN** `mix deps.get` runs after the first round and before the second round's gates

#### Scenario: no lock changed {#coding-loop/FR-255/S4}
- **WHEN** a moved `origin/main` leaves every `mix.lock` unchanged
- **THEN** `mix deps.get` does not run

#### Scenario: deps.get fails {#coding-loop/FR-255/S5}
- **WHEN** `mix deps.get` exits non-zero
- **THEN** the command fails naming `mix deps.get`, the directory and the fix, and no gate runs
