# host-backup Specification

## Purpose
The backup a deploy takes, the escrow keys, and the restore and passphrase rules.

## Requirements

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

### Requirement: `deployment/FR-148` — the escrow captures the operator's settings

The `escrow` tag SHALL capture each name in `lagrange_operator_settings` that the release environment sets, whether or not the name looks like a secret, under `secrets` as `ENV.<NAME>`, so a value a converge cannot regenerate returns on a new host. Its value SHALL be encrypted like every other value and no task SHALL print it. A name a converge derives stays out, whichever list holds it.

#### Scenario: a declared setting {#deployment/FR-148/S1}
- **WHEN** `lagrange_operator_settings` names a variable the release environment sets, and its name matches no secret pattern
- **THEN** the escrow holds `ENV.<NAME>` as ciphertext and the restore's seed of the environment returns the value

#### Scenario: an undeclared or derived name {#deployment/FR-148/S2}
- **WHEN** the release environment sets a variable no list declares, or a variable named in both `lagrange_operator_settings` and `lagrange_escrow_env_derived`
- **THEN** the escrow holds no key for it

### Requirement: `deployment/FR-201` — a restore refuses to generate a backup passphrase

With backups on, a restore SHALL NOT generate a secret that encrypts stored copies. When such a secret's file is missing, the restore SHALL stop before generating anything and name each one missing. A secret already on the host SHALL NOT stop it, and a converge that is not a restore SHALL still generate them on a fresh host.

#### Scenario: the escrow lacks passphrases {#deployment/FR-201/S1}
- **WHEN** a restore reaches the backup secrets with the `PGBACKREST_CIPHER_PASS` and `RESTIC_PASSWORD` files missing
- **THEN** it fails naming both, and no secret file is written

#### Scenario: the passphrases are on the host {#deployment/FR-201/S2}
- **WHEN** a restore reaches the backup secrets with every passphrase file present and an access key missing
- **THEN** it does not refuse, and the access key is generated

#### Scenario: a converge on a fresh host {#deployment/FR-201/S3}
- **WHEN** a converge that is not a restore reaches the backup secrets with no file present
- **THEN** it does not refuse, and every secret is generated

### Requirement: `deployment/FR-211` — a host that holds backups refuses to generate a new passphrase

With backups on, a converge SHALL NOT generate a secret that encrypts stored copies when the file that carries that secret to its tool is already on the host. `PGBACKREST_CIPHER_PASS` is carried by `pgbackrest.conf`, `RESTIC_PASSWORD` by the restic environment, and `RCLONE_CRYPT_PASSWORD` and `RCLONE_CRYPT_SALT` by the rclone environment. The converge SHALL stop before any secret is generated and before any of those files is rewritten, name each secret and file, and point at the escrow or the restore page. A secret on the host, or one whose file is not on the host, SHALL NOT stop it, and `--check` SHALL NOT refuse.

#### Scenario: a carrying file without its secret {#deployment/FR-211/S1}
- **WHEN** a converge reaches the backup secrets with `pgbackrest.conf`, the restic environment or the rclone environment present and the matching secret file missing
- **THEN** it fails naming that secret and file, the escrow and the restore page, no secret file is written, and the file is unchanged

#### Scenario: the secrets are on the host {#deployment/FR-211/S2}
- **WHEN** a converge reaches the backup secrets with all three files and every passphrase file present and an access key missing
- **THEN** it does not refuse, the access key is generated, and each passphrase keeps its value

#### Scenario: a fresh host {#deployment/FR-211/S3}
- **WHEN** a converge reaches the backup secrets with a passphrase's file and its secret file both missing
- **THEN** it does not refuse and that passphrase is generated, whichever other files exist

#### Scenario: a check {#deployment/FR-211/S4}
- **WHEN** `--check` reaches the backup secrets with a carrying file present and its secret file missing
- **THEN** it does not refuse and writes nothing

### Requirement: `deployment/FR-212` — a host that has converged refuses to replace a secret its data or logins depend on

A row of `lagrange_generated_secrets` marked `irreplaceable` holds stored data or a login the host cannot reset by writing its file. When `lagrange_restore_env_file` exists and a marked row has no secret file, a converge that is not a restore SHALL stop before any secret is generated, after renamed files have been adopted, and name each secret and the environment file, the escrow and the restore page. An unmarked row, or one with `irreplaceable: false`, SHALL NOT stop it, a host without that file SHALL still generate, a restore SHALL NOT refuse here, and `--check` SHALL NOT refuse.

#### Scenario: a marked secret is missing {#deployment/FR-212/S1}
- **WHEN** a converge reaches the generated secrets with the release environment present and a marked row's file missing
- **THEN** it fails naming that secret, the file, the escrow and the restore page, no secret file is written, and the environment is unchanged

#### Scenario: a renamed file still counts as held {#deployment/FR-212/S2}
- **WHEN** a marked row's file is missing and its former file under `lagrange_env_renames` exists
- **THEN** the file is adopted, the converge does not refuse, and the row keeps the former value

#### Scenario: only unmarked rows are missing {#deployment/FR-212/S3}
- **WHEN** the release environment is present, every marked file is present and an unmarked file is missing
- **THEN** it does not refuse, the unmarked secret is generated, and each marked secret keeps its value

#### Scenario: a fresh host {#deployment/FR-212/S4}
- **WHEN** a converge reaches the generated secrets with no release environment and no secret file
- **THEN** it does not refuse and every secret is generated

#### Scenario: a check {#deployment/FR-212/S5}
- **WHEN** `--check` reaches the generated secrets with the release environment present and a marked file missing
- **THEN** it does not refuse and writes nothing

#### Scenario: a restore {#deployment/FR-212/S6}
- **WHEN** a restore reaches the generated secrets with the environment it seeded present and a marked file the escrow lacks
- **THEN** this refusal does not fire, and `lagrange_restore_required_secrets` stays the restore's guard
