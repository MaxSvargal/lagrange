## 1. The disk keeper (`deployment/FR-1673`)

- [ ] 1.1 Write `deployment/FR-1673/S1` and `S2` first in `packages/lagrange_host/test/loop_host_disk_keeper_test.exs` with stub `apt-get`, `docker` and `df`, a run directory holding two listening unix sockets, and backdated files; red on the base, which has no script. Then add `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-disk-keeper`. Fault-injection plan: drop `-name "$pattern"` from the log removal (caught by S1, the 20-day-old `old.md` goes); add `--all` to the image prune (caught by S1's refute); stop at the first failed step (caught by S2, the old log stays). {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_disk_keeper_test.exs` green (run on 178).
- [ ] 1.2 Write `deployment/FR-1673/S3` first in the same file (a `:local_play` test). Then add `tasks/disk_keeper.yml`, the service and timer templates, the include in `tasks/main.yml` and the `lagrange_disk_keeper_*` defaults of the loop_host role. Fault-injection plan: render the timer `daily` (caught by S3's `OnCalendar=hourly`); drop the logs loop of the service (caught by S3's ExecStart line). {after: 1.1} {tokens: 15000}
  Verify: the same test file green with local plays (run on 178).

## 2. The health floor (`coding-loop/FR-1908`)

- [ ] 2.1 Write `coding-loop/FR-1908/S1` first in `packages/lagrange_loop/test/lagrange/loop/worktree_sweep_test.exs`. Then add `--disk-floor` to `health` in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` (passed as `limits: [disk_free_percent: N]` to `Lagrange.Loop.HealthPass.run/2`), `--disk-floor {{ lagrange_health_disk_floor }}` to `templates/lagrange-health.service.j2` and `lagrange_health_disk_floor: 20` to the role's defaults. Fault-injection plan: compare with the module limit instead of the option's (caught by S1's second pass); drop the switch from the service template (caught by `deployment/FR-1673/S3`). {tokens: 10000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/worktree_sweep_test.exs` green (run on 178).

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `MIX_ENV=test mix compile --warnings-as-errors` and the 178 `step:affected` gate. Verify each exits 0. {tokens: 10000}
