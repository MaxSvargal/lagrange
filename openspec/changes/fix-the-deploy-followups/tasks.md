## 1. The migration's down

- [x] 1.1 Remove `concurrently: true` from the down; verify `platform/FR-104/S1`; oracle: before the fix the rollback raises 25001 on the test server.

## 2. Machine-wide whole claims

- [x] 2.1 Refuse at the claim and at the declaration; verify `testing/FR-937/S1`, `testing/FR-937/S2`, `testing/FR-937/S3`; oracle: grep finds no `{:machine` resource claimed `:exclusive` in this repository.

## 3. The watchdog

- [x] 3.1 Replace `last` with `running`; verify `testing/FR-922/S2`, `testing/FR-922/S4`; oracle: a hung async test is named after another module's test finished.

## 4. The `release_env` tag

- [x] 4.1 Correct the moduledoc, changelog and archived design; oracle: `ansible-playbook --list-tasks --tags release_env` lists the secret generation, the platform database and the epmd stop. {no-behavior: docs that now state what the tag runs}

## 5. `mix host.deploy`

- [x] 5.1 Report the cutover as an item, and exit 1 or 3; verify `deployment/FR-200/S1`, `deployment/FR-200/S2`, `deployment/FR-200/S3`; oracle: `mix host.deploy` through the real Mix CLI against a stub `ssh` exits 3.

## 6. CI's tools

- [x] 6.1 Add `sops` and `age` to `mise.toml`; oracle: `.gitlab-ci.yml` runs `mix prepush`, which runs the host suite, whose escrow tests execute both. {no-behavior: a toolchain pin}

## 7. Backup passphrases on a restore

- [x] 7.1 Refuse before generating; verify `deployment/FR-201/S1`, `deployment/FR-201/S2`, `deployment/FR-201/S3`; oracle: a local play over the real task file.

## 8. Backup passphrases on a plain converge

- [x] 8.1 Refuse before generating where the carrying file exists; verify `deployment/FR-211/S1`, `deployment/FR-211/S2`, `deployment/FR-211/S3`, `deployment/FR-211/S4`; oracle: a local play over the real task file.

## 9. Generated secrets on a plain converge

- [x] 9.1 Refuse before generating where the release environment exists and a marked row has no file; verify `deployment/FR-212/S1`, `deployment/FR-212/S2`, `deployment/FR-212/S3`, `deployment/FR-212/S4`, `deployment/FR-212/S5`, `deployment/FR-212/S6`; oracle: a local play over the real task file.
