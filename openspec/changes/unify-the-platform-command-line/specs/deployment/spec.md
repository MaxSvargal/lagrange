## ADDED Requirements

### Requirement: `deployment/FR-353` - host tasks refuse unknown flags and a dry run runs nothing

`host.status`, `host.rollback`, `host.run` and `host.*` in general SHALL parse
with `OptionParser.parse!` and refuse an unknown flag with exit 64, so
`--hots X` never acts on the default host. `--dry-run` SHALL print the plan
and run nothing: `host.converge --dry-run` prints the playbook command and
the hosts and does not run `ansible-playbook --check --diff`; `--check` keeps
that meaning.

#### Scenario: a misspelt host flag is refused {#deployment/FR-353/S1}
- **GIVEN** `host.rollback --hots staging`
- **WHEN** it runs
- **THEN** it exits 64 and no ssh command is sent

#### Scenario: converge dry run starts no process {#deployment/FR-353/S2}
- **GIVEN** `host.converge --dry-run`
- **WHEN** it runs
- **THEN** no `ansible-playbook` process starts

### Requirement: `deployment/FR-354` - lagrange-prepush is idempotent on a sha and has its own exit codes

`lagrange-prepush BRANCH` for a sha whose unit is active SHALL print the
unit, log and exit file and exit 0, without deleting the log or exit file and
without starting a second unit. Its own errors SHALL exit 64 to 69, never 2,
so they cannot be taken for the exit code of `mix`. `lagrange-prepush --list`
SHALL list the units with branch and sha, and `--wait` and `--cancel` SHALL
accept a branch.

#### Scenario: a second start of the same sha {#deployment/FR-354/S1}
- **GIVEN** an active unit for sha S
- **WHEN** `lagrange-prepush BRANCH S` runs again
- **THEN** it prints the unit, exits 0 and the log file is unchanged

#### Scenario: an own error is not mix's {#deployment/FR-354/S2}
- **GIVEN** a branch the mirror does not hold
- **WHEN** the script runs
- **THEN** it exits with a code from 64 to 69
