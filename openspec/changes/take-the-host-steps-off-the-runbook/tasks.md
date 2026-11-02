## 1. Restore guard and changelog

- [x] 1.1 Replace `lagrange_backup_platform_unit` with `lagrange_backup_platform_units` and make `need_stopped` read each unit's state; verify `deployment/FR-147/S1`, `deployment/FR-147/S2`; oracle: the rendered script, run against a stub `systemctl`, exits 1 naming `shop@b.service` and a draining `demo@b.service`.
- [x] 1.2 Correct the changelog's `AXONN_` line; oracle: `roles/alerting/tasks/main.yml` fails on an old file and `tasks/healthchecks.yml` on an escrow without the new key.
- [x] 1.3 Grep for `axonn_restore` and `axonn-restore` in the Lagrange tree; oracle: no hit outside `openspec/changes/archive`.

## 2. Backup before setup

- [x] 2.1 `backup_before_setup` in `release.sh`, for `switch_to` and `activate_in_place`; verify `deployment/FR-145/S1`, `deployment/FR-145/S2`; oracle: with the unit failing, the shim records no setup start, and `current` still names the old release.
- [x] 2.2 The per-product unit, its removal with backups off, and the sudoers line; verify `deployment/FR-145/S3`; oracle: a local play installs and removes both units, and the rendered sudoers names the unit.
- [x] 2.3 The dump script takes product names; verify `deployment/FR-145/S4`; oracle: `demo` alone exits 0 with `shop` failing, and no name exits 1 naming `shop`.

## 3. The previous release environment

- [ ] 3.1 Keep and remove `<product>.env.previous`; verify `deployment/FR-146/S1`, `deployment/FR-146/S2`; oracle: a local play over a real file.

## 4. Operator settings in the escrow

- [ ] 4.1 `lagrange_operator_settings` joins `collect.yml`'s selection; verify `deployment/FR-148/S1`, `deployment/FR-148/S2`; oracle: the selection run in a local play over a real file, and the `escrow` molecule scenario's ciphertext check.

## 5. Escrow setup

- [ ] 5.1 `mix host.escrow_init`; verify `deployment/FR-149/S1`, `deployment/FR-149/S2`, `deployment/FR-149/S3`; oracle: real `age-keygen` and `sops`, opening with each key alone.
- [ ] 5.2 The escrow role names the task and creates `ops/secrets`; oracle: a repository with no `ops/secrets` converges in the `escrow` scenario.
