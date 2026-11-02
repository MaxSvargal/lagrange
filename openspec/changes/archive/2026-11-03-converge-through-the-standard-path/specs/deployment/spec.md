## ADDED Requirements

### Requirement: `deployment/FR-196` — the registry role is retired

The host playbook of a product SHALL NOT carry the `registry` role.

#### Scenario: the registry role is gone {#deployment/FR-196/S1}

- **WHEN** a product's host playbook is derived, with or without the hosting extension
- **THEN** `site.yml` names no `registry` role

### Requirement: `deployment/FR-197` — a check says what it proved

`mix host.converge --check` SHALL exit non-zero when a read-back or a role's assertion really failed, or when a refusal stopped the run. It SHALL report a failure that an earlier task's not really running could explain as unproven, and SHALL run on past it. A refusal SHALL stop a check as it stops a converge. The report SHALL name a task, its role and its host, and SHALL hold no task result.

#### Scenario: a read-back that really failed exits non-zero {#deployment/FR-197/S1}

- **WHEN** a check runs and a read-back fails with nothing earlier in its role changed
- **THEN** ansible still reaches the last role, the task exits non-zero, and the report names each such read-back

#### Scenario: a failure after a task that did not run is unproven {#deployment/FR-197/S2}

- **WHEN** a check runs and a task fails after an earlier task of its role would have changed or was skipped, or its read was skipped, or a module failed
- **THEN** the report warns of it as unproven, no value appears, and the task exits 0

#### Scenario: a refusal stops the check {#deployment/FR-197/S3}

- **WHEN** a check reaches a refusal such as a foreign product, a rename conflict or an old secret file name
- **THEN** ansible stops with `failed=1`, later roles do not run, and the task exits non-zero naming it

### Requirement: `deployment/FR-198` — a check names what a converge changes in the release environment

`mix host.converge --check` SHALL report, for each product, every conflict between a variable's old and new names at once, and each name of the host's release environment a converge would change, with what decides it. A conflict SHALL fail the check. Another difference SHALL warn. It SHALL use the converge's template, renames and filter, and SHALL print no value. `mix host.status` SHALL report the product's readiness unit.

#### Scenario: every conflict at once {#deployment/FR-198/S1}

- **WHEN** a host's file holds two groups of names with different values
- **THEN** the converge's filter names both groups together, a check stops on them, no value appears, and the file is unchanged

#### Scenario: what decides each name {#deployment/FR-198/S2}

- **WHEN** a name of the host's file differs from what the template renders
- **THEN** the report names it and whether the secret file, a generated secret or the template wins, or that a converge removes it, and quotes no value

#### Scenario: a value the release reads the same is no difference {#deployment/FR-198/S3}

- **WHEN** a URL differs only in its encoding, or a renamed value is carried over
- **THEN** the report does not name it

#### Scenario: status names readiness {#deployment/FR-198/S4}

- **WHEN** `mix host.status` runs and the product's ready unit is not active
- **THEN** it fails naming that unit and that Caddy stays stopped until the unit is active

### Requirement: `deployment/FR-199` — the name table decides the provisioner role

The host playbook SHALL render the provisioner role a product's name table holds, and SHALL write the variable once. A product SHALL NOT need a host variable for it. A host variable SHALL still outrank it.

#### Scenario: a declared name reaches the release environment {#deployment/FR-199/S1}

- **WHEN** a product declares `provisioner_role` in `names`, with no host variable
- **THEN** its derived playbook renders `LAGRANGE_TENANT_DB_USERNAME` with that name

#### Scenario: a product declaring nothing keeps the default {#deployment/FR-199/S2}

- **WHEN** a product declares no `provisioner_role`
- **THEN** the render is the role's default, and a product without the hosting extension's manifest gains no such key

#### Scenario: one key and a host variable's precedence {#deployment/FR-199/S3}

- **WHEN** a product's own `roles.exs` sets the variable, or its inventory host sets it
- **THEN** `extensions.yml` holds one key with the table's value, and the host variable outranks it

## MODIFIED Requirements

### Requirement: `deployment/FR-096` — host tasks preview and report as data

Every host task that changes a host SHALL accept `--dry-run`, which SHALL
print the commands it would run and the host, and SHALL run none of them.
Every host task SHALL accept `--json`, which SHALL print its items as JSON
objects with a status, an item, a detail and, for a failing item, the next
command to run. Every failing item SHALL name its next command in the text
output too. `mix host.converge --check` SHALL run to the end of the play on a host the
converge has not touched yet, unless a refusal stops it.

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
