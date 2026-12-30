## 1. The sshd guard and AllowUsers (`deployment/FR-2029`, `deployment/FR-2024`)

- [x] 1.1 Write `deployment/FR-2029/S1` first in `packages/lagrange_host/test/access_ssh_guard_test.exs` (a `:local_play` case rendering the jail from `LagrangeHost.Fleet.derive/2`); red on the base, which has no jail and no `addresses`. Then add `addresses` to `LagrangeHost.Fleet.derive/2`, `tasks/guard.yml`, `templates/lagrange-sshd.local.j2`, the `Restart fail2ban` handlers and `lagrange_ssh_guard_allow` to the `access` role, and `/etc/fail2ban/jail.d` to the package-made directories of `role_dest_dirs_test.exs`. {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test --include local_play test/access_ssh_guard_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/access/templates/lagrange-sshd.local.j2 -- the fleet's addresses dropped from `ignoreip`
  Caught-by: packages/lagrange_host/test/access_ssh_guard_test.exs:217 -- deployment/FR-2029/S1
- [x] 1.2 Write `deployment/FR-2024/S1` to `S4` first in the same file, with `sshd -t` and `sshd -T` over the rendered drop-in and a scratch host key; red on the base, which renders no AllowUsers. Then add `lagrange_ssh_extra_users`, `lagrange_ssh_allow_users` and `lagrange_ssh_home_root` to the defaults, `tasks/allow_users.yml`, the drop-in as `templates/00-product-hardening.conf.j2` with its AllowUsers line, and the import and `validate: sshd -t -f %s` in `tasks/sshd.yml`. {after: 1.1} {tokens: 40000}
  Verify: the same test file green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/access/defaults/main.yml -- `lagrange_ssh_extra_users` dropped from `lagrange_ssh_allow_users`
  Caught-by: packages/lagrange_host/test/access_ssh_guard_test.exs:136 -- deployment/FR-2024/S1
  Fault-injection: packages/lagrange_host/priv/ansible/roles/access/tasks/allow_users.yml -- the lockout assert reduced to `true`
  Caught-by: packages/lagrange_host/test/access_ssh_guard_test.exs:169 -- deployment/FR-2024/S2

## 2. The host backup (`deployment/FR-2025`, `deployment/FR-2026`)

- [x] 2.1 Write `deployment/FR-2025/S1` to `S4` first in `packages/lagrange_host/test/host_backup_test.exs`, with real `git`, `tar` and `sha256sum` and stub `ssh`, `runuser`, `psql`, `pg_dumpall`, `pg_dump` and `pg_restore`; red on the base, which has no script. Then add `packages/lagrange_host/priv/ansible/roles/host_backup/files/lagrange-host-backup`. {tokens: 40000}
  Verify: `cd packages/lagrange_host && mix test test/host_backup_test.exs` green; `shellcheck` clean.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/host_backup/files/lagrange-host-backup -- `head -n -$keep` changed to `head -n -8`
  Caught-by: packages/lagrange_host/test/host_backup_test.exs:156 -- deployment/FR-2025/S2
  Fault-injection: packages/lagrange_host/priv/ansible/roles/host_backup/files/lagrange-host-backup -- the `pg_restore --list` check removed
  Caught-by: packages/lagrange_host/test/host_backup_test.exs:172 -- deployment/FR-2025/S3
- [x] 2.2 Write `deployment/FR-2026/S1` and `S2` first in `packages/lagrange_host/test/host_backup_role_test.exs` (`:local_play`); red on the base, which has no role. Then add the `host_backup` role (defaults, tasks, the environment file, service and timer templates), list it in `roles.exs` and in the loop play after `loop_host`, and follow it in `host_plays_test.exs`. {after: 2.1} {tokens: 25000}
  Verify: `mix test --include local_play test/host_backup_role_test.exs test/host_plays_test.exs test/role_dest_dirs_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/host_backup/tasks/main.yml -- `creates:` dropped from the key task
  Caught-by: packages/lagrange_host/test/host_backup_role_test.exs:50 -- deployment/FR-2026/S1

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `openspec validate guard-loop-host-ssh-and-back-up-its-mirrors --strict`, `mix gatehouse.openspec.ids`, `MIX_ENV=test mix compile --warnings-as-errors` and `mix precommit`. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified 2026-12-31 on main 1bc0df232e: `openspec validate guard-loop-host-ssh-and-back-up-its-mirrors --strict` exit 0, `mix gatehouse.openspec.ids` exit 0 (0 collisions), `mix openspec.check` exit 0. `MIX_ENV=test mix compile --warnings-as-errors` exit 0, `mix gatehouse.step source_rules,format` passed. `mix precommit` was not run in this lane (a lane may not run it): the recorded run is green on 2026-12-29 on tree d71db2f435ec, which holds this change. No `mix prepush`: the owner removed it as a condition on 10.12.2026, it runs on the server after a landing.
