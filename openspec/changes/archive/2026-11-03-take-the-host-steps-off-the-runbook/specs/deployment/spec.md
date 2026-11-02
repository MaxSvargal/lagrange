## ADDED Requirements

### Requirement: `deployment/FR-145` — a deploy takes the product's backup before setup

`release.sh activate` SHALL dump the product's database, through the unit the backups role installs, before it runs setup. A failed dump SHALL stop the deploy before setup, with the old release still serving. The unit SHALL exist exactly while backups are enabled, and with no unit the deploy SHALL proceed and say so. The dump SHALL cover only the deploying product, so that one product's failed dump stops no other product's deploy. `rollback` and `--no-start` run no setup and take no backup.

#### Scenario: the backup fails {#deployment/FR-145/S1}
- **WHEN** `release.sh activate` starts `<product>-backup-before-setup.service` and it fails
- **THEN** setup does not start, no slot starts, `current` still names the old release, and the error names the unit and the old release

#### Scenario: no backup unit on the host {#deployment/FR-145/S2}
- **WHEN** `release.sh activate` runs where `<product>-backup-before-setup.service` is not installed
- **THEN** the deploy proceeds through setup and its output says no backup was taken

#### Scenario: the unit follows the setting {#deployment/FR-145/S3}
- **WHEN** the backups role converges with `lagrange_backups_enabled` true for two products
- **THEN** each product has a unit whose `ExecStart` dumps that product alone, and the cutover account may start its own; with the setting false the role removes them

#### Scenario: a dump for one product leaves the other {#deployment/FR-145/S4}
- **WHEN** `<host>-product-dumps demo` runs on a host that also carries `shop`, whose dump would fail
- **THEN** it exits 0 having dumped only `demo`, while with no argument it dumps both and exits non-zero naming `shop`

### Requirement: `deployment/FR-146` — a rewrite of the release environment keeps the previous file through the overlap

A converge that changes `/etc/<product>/<product>.env` SHALL keep the file it replaced at `<product>.env.previous`, with the same mode and owner. The copy SHALL be removed by the first converge that changes nothing, once the file no longer holds a rename overlap. No task SHALL print the copy or its values.

#### Scenario: the file changes {#deployment/FR-146/S1}
- **WHEN** a converge rewrites the release environment
- **THEN** `<product>.env.previous` holds the replaced bytes at mode 0600 under the file's owner, and the output carries no value

#### Scenario: the overlap ends {#deployment/FR-146/S2}
- **WHEN** a converge changes nothing and the file holds no overlap marker
- **THEN** `<product>.env.previous` is gone, while a converge over a file that still holds the marker keeps it

### Requirement: `deployment/FR-147` — an in-place restore refuses while any product's unit serves

`<host>-restore ... --in-place` SHALL refuse while any unit serving a product on the host is not stopped, the slot units `<product>@a` and `<product>@b` and the single unit `<product>` alike, for every product the host carries, and SHALL name that unit. A draining or starting unit counts as running.

#### Scenario: a slot is serving {#deployment/FR-147/S1}
- **WHEN** `demo@a.service`, `shop@b.service` or `demo.service` is active or deactivating and `demo-restore cluster tenants --in-place` runs
- **THEN** it exits 1 naming the unit, and no restore starts

#### Scenario: every unit is stopped {#deployment/FR-147/S2}
- **WHEN** every product's units are inactive or failed and the cluster is stopped
- **THEN** the restore runs

### Requirement: `deployment/FR-148` — the escrow captures the operator's settings

The `escrow` tag SHALL capture each name in `lagrange_operator_settings` that the release environment sets, whether or not the name looks like a secret, under `secrets` as `ENV.<NAME>`, so a value a converge cannot regenerate returns on a new host. Its value SHALL be encrypted like every other value and no task SHALL print it. A name a converge derives stays out, whichever list holds it.

#### Scenario: a declared setting {#deployment/FR-148/S1}
- **WHEN** `lagrange_operator_settings` names a variable the release environment sets, and its name matches no secret pattern
- **THEN** the escrow holds `ENV.<NAME>` as ciphertext and the restore's seed of the environment returns the value

#### Scenario: an undeclared or derived name {#deployment/FR-148/S2}
- **WHEN** the release environment sets a variable no list declares, or a variable named in both `lagrange_operator_settings` and `lagrange_escrow_env_derived`
- **THEN** the escrow holds no key for it

### Requirement: `deployment/FR-149` — `mix host.escrow_init` sets up a product's escrow keys once

`mix host.escrow_init` SHALL create an operator and a recovery age key at mode 0600 in a directory outside the repository, and write `.sops.yaml` with their public keys in the form the `escrow` role reads. It SHALL refuse, changing nothing, when `.sops.yaml` or either key exists, or when the directory is inside the repository. It SHALL print the public keys, where the private files are, and the instruction to move them offline, and never a private key.

#### Scenario: a first run {#deployment/FR-149/S1}
- **WHEN** the task runs in a repository with no `.sops.yaml`
- **THEN** both key files exist at mode 0600, and a document sops encrypts under the written `.sops.yaml` opens with either key alone, leaving `digests` in clear

#### Scenario: a run over what exists {#deployment/FR-149/S2}
- **WHEN** `.sops.yaml` or a key file exists, or the key directory resolves inside the repository
- **THEN** the task fails naming it, and no file changes

#### Scenario: what it prints {#deployment/FR-149/S3}
- **WHEN** the task succeeds
- **THEN** the output holds both public keys, both private file paths and the instruction to move them offline, and no `AGE-SECRET-KEY`
