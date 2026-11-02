## 1. Restore guard and changelog

- [x] 1.1 Replace `lagrange_backup_platform_unit` with `lagrange_backup_platform_units` and make `need_stopped` read each unit's state; verify `deployment/FR-147/S1`, `deployment/FR-147/S2`; oracle: the rendered script, run against a stub `systemctl`, exits 1 naming `shop@b.service` and a draining `demo@b.service`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/backups/templates/product-restore.j2 -- `need_stopped` never refused a running unit
  Caught-by: packages/lagrange_host/test/restore_guard_test.exs:72 -- "S1: a serving or draining unit of any product refuses naming it"
- [x] 1.2 Correct the changelog's `AXONN_` line; oracle: `roles/alerting/tasks/main.yml` fails on an old file and `tasks/healthchecks.yml` on an escrow without the new key. {no-behavior: a changelog line}
- [x] 1.3 Grep for `axonn_restore` and `axonn-restore` in the Lagrange tree; oracle: no hit outside `openspec/changes/archive`. {no-behavior: a search that found nothing to change}

## 2. Backup before setup

- [x] 2.1 `backup_before_setup` in `release.sh`, for `switch_to` and `activate_in_place`; verify `deployment/FR-145/S1`, `deployment/FR-145/S2`; oracle: with the unit failing, the shim records no setup start, and `current` still names the old release.
  Fault-injection: packages/lagrange_host/priv/bin/release.sh -- `switch_to` never called `backup_before_setup`
  Caught-by: packages/lagrange_host/test/release_backup_test.exs:83 -- "S1: a failed backup stops the deploy before setup with the old release serving"
- [x] 2.2 The per-product unit, its removal with backups off, and the sudoers line; verify `deployment/FR-145/S3`; oracle: a local play installs and removes both units, and the rendered sudoers names the unit.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/accounts/templates/cutover.sudoers.j2 -- the cutover account lost the unit's start line
  Caught-by: packages/lagrange_host/test/backup_before_setup_test.exs:52 -- "the cutover account may start its own product's unit"
- [x] 2.3 The dump script takes product names; verify `deployment/FR-145/S4`; oracle: `demo` alone exits 0 with `shop` failing, and no name exits 1 naming `shop`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/backups/templates/product-product-dumps.j2 -- a named product still dumped every product
  Caught-by: packages/lagrange_host/test/backup_before_setup_test.exs:166 -- "a named product leaves the broken other"

## 3. The previous release environment

- [x] 3.1 Keep and remove `<product>.env.previous`; verify `deployment/FR-146/S1`, `deployment/FR-146/S2`; oracle: a local play over a real file.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/tasks/release_env.yml -- the template kept no copy of the replaced file
  Caught-by: packages/lagrange_host/test/release_env_previous_test.exs:73 -- "S1: a rewrite keeps the replaced bytes at its mode, and prints no value"

## 4. Operator settings in the escrow

- [x] 4.1 `lagrange_operator_settings` joins `collect.yml`'s selection; verify `deployment/FR-148/S1`, `deployment/FR-148/S2`; oracle: the selection run in a local play over a real file, and the `escrow` molecule scenario's ciphertext check.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/escrow/tasks/collect.yml -- the selection dropped the declared settings
  Caught-by: packages/lagrange_host/test/escrow_settings_test.exs:88 -- "S1: a declared setting is ciphertext in the file and the role prints no value"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/escrow/tasks/main.yml -- the read-back ran with no value to grep for
  Caught-by: packages/lagrange_host/test/escrow_settings_test.exs:150 -- "S1: a host that holds only settings captures them with no value to grep for"

## 5. Escrow setup

- [x] 5.1 `mix host.escrow_init`; verify `deployment/FR-149/S1`, `deployment/FR-149/S2`, `deployment/FR-149/S3`; oracle: real `age-keygen` and `sops`, opening with each key alone.
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.escrow_init.ex -- `inside?/2` compared the paths without resolving links, by hand as `mix mutate`'s baseline is red in `packages/lagrange_ai`
  Caught-by: packages/lagrange_host/test/host_escrow_init_test.exs:103 -- "S2: a directory inside the repository stops it, also through a link"
- [x] 5.2 The escrow role names the task and creates `ops/secrets`; oracle: a repository with no `ops/secrets` converges in the `escrow` scenario.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/escrow/tasks/main.yml -- the role no longer created `ops/secrets`
  Caught-by: packages/lagrange_host/test/escrow_settings_test.exs:88 -- "S1: a declared setting is ciphertext in the file and the role prints no value"
