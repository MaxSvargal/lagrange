## MODIFIED Requirements

### Requirement: `deployment/FR-096` — host tasks preview and report as data

Every host task that changes a host SHALL accept `--dry-run`, which SHALL
print the commands it would run and the host, and SHALL run none of them.
Every host task SHALL accept `--json`, which SHALL print its items as JSON
objects with a status, an item, a detail and, for a failing item, the next
command to run. Every failing item SHALL name its next command in the text
output too. `mix host.converge --check` SHALL run to the end of the play on a host the
converge has not touched yet.

#### Scenario: a dry-run deploy touches nothing {#deployment/FR-096/S1}

- **WHEN** `mix host.deploy --dry-run` runs
- **THEN** it prints the push and the remote deploy command and makes no remote call

#### Scenario: status prints as JSON {#deployment/FR-096/S2}

- **WHEN** `mix host.status --json` runs and one unit has failed
- **THEN** it prints one object per item, and the failed unit's object names the command to read its logs

#### Scenario: a failure names the next command {#deployment/FR-096/S3}

- **WHEN** a deploy succeeds and the status finds a failing item
- **THEN** the output ends with the command that moves that item forward

#### Scenario: a check on a fresh host reaches the last role {#deployment/FR-096/S4}

- **WHEN** `mix host.converge --check` runs on a host with no serving account, so the tasks that read its uid fail
- **THEN** those failures are ignored, and no conditional evaluated outside the play's `ignore_errors` stops the run before the last role

#### Scenario: a rehearsal runs production's Ansible {#deployment/FR-096/S5}

- **WHEN** `mix host.rehearse` runs Molecule
- **THEN** the run takes the `ansible-core` that `tools.pin` holds, the one a converge takes
