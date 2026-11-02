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
