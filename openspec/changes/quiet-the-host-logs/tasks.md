## 1. The settings

- [ ] 1.1 Write `deployment/FR-2216/S1` and `S2` first in `packages/lagrange_host/test/host_log_levels_test.exs`, reading `roles/databases/tasks/pgbouncer_logs.yml` and `roles/databases/defaults/main.yml` the way `base_logrotate_test.exs` reads a role: the task edits `log_connections` and `log_disconnections` with `lineinfile`, is guarded by a `stat` of the ini, notifies a reload handler, and the defaults are 0; red on the base, where no such file exists. Then add the task file, include it from `roles/databases/tasks/main.yml` under tag `databases`, add the defaults and the `Reload pgbouncer` handler, and the read-back of design D4. Verify S1 and S2 and `mix test test/host_log_levels_test.exs test/role_include_tags_test.exs test/role_dest_dirs_test.exs`. Oracle: the parsed task list; a task that restarts in place of a reload fails S1. {tokens: 25000} {tier: standard}
  Fault-injection plan: set the default of `lagrange_pgbouncer_log_connections` to 1; S1 fails on the default.
- [ ] 1.2 After 1.1, write `deployment/FR-2216/S3` and `S4` first in the same file, reading `roles/backups/templates/product-backup-tls.conf.j2` and `roles/objects/tasks/` for the read-back; red on the base, where the template has no `debug` line and no read-back exists. Then add `debug = warning` to the template and the garage environment read-back task of design D3. Verify S3, S4 and `mix test test/host_backup_role_test.exs`. Oracle: the template text and the read-back task's `assert` condition. {tokens: 20000} {tier: standard}
  Fault-injection plan: change `debug = warning` to `debug = notice`; S3 fails on the line.
- [ ] 1.3 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate quiet-the-host-logs --strict`. Verify each exits 0. {tokens: 5000} {tier: standard}

## 2. Hosts

- [ ] 2.1 {orchestrator: converge host 130 and read syslog growth the next day} Verify `/var/log/syslog` grows by well under 100M a day. {no-behavior: reading the converged host} {tokens: 3000} {tier: standard}
