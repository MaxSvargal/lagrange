## ADDED Requirements

### Requirement: `deployment/FR-200` — a deploy says whether its cutover failed

`mix host.deploy` SHALL report the cutover apart from the checks after it. A failed cutover SHALL exit 1. A good cutover whose later check failed SHALL exit 3, name the failing check and tell the operator not to deploy again, because a second deploy moves `previous` off the release a rollback needs. Neither SHALL exit 0.

#### Scenario: the cutover fails {#deployment/FR-200/S1}
- **WHEN** `deploy.sh` exits non-zero
- **THEN** the task prints `fail cutover`, raises saying the cutover failed, and exits 1

#### Scenario: a later check fails {#deployment/FR-200/S2}
- **WHEN** `deploy.sh` exits 0 and a status item fails
- **THEN** the task prints `ok cutover` and a warning not to run `mix host.deploy` again, exits 3, and no item's next command is `mix host.deploy`

#### Scenario: nothing fails, or nothing was started {#deployment/FR-200/S3}
- **WHEN** every status item passes, or `--no-start` was given and an item fails
- **THEN** the first exits 0 with `ok cutover`, and the second exits 1 with no cutover item and no warning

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
