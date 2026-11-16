## ADDED Requirements

### Requirement: `coding-loop/FR-420` - a rehearsal finds the agent CLI in the account's own bin directory

When the agent executable of a rehearsal is a bare name that PATH does not resolve, the rehearsal SHALL use `$HOME/.local/bin/<name>` when that file is executable, the directory the loop's own commands put first on PATH. When neither resolves, its refusal SHALL name PATH and that directory.

#### Scenario: a PATH without the CLI {#coding-loop/FR-420/S1}
- **GIVEN** `HOME` holding an executable fake `claude` in `.local/bin` that prints a version, and a PATH of `/usr/bin:/bin` only
- **WHEN** a rehearsal starts with the executable `claude`
- **THEN** it reads the version from `$HOME/.local/bin/claude` and does not refuse for a missing CLI

#### Scenario: no CLI anywhere {#coding-loop/FR-420/S2}
- **GIVEN** the PATH of S1 and an empty `$HOME/.local/bin`
- **WHEN** a rehearsal starts with the executable `claude`
- **THEN** it returns an error naming `PATH` and `<HOME>/.local/bin` and starts no turn
