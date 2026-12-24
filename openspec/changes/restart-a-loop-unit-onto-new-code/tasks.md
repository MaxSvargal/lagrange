## 1. The restart

- [ ] 1.1 Write `deployment/FR-284/S1` to `S4` first in `packages/lagrange_host/test/loop_host_unit_restart_moved_test.exs` (S1, S2) and `loop_host_unit_restart_quiet_test.exs` (S3, S4), split by `split-the-last-long-pole-test-files` SCR-001, red while the role never restarts an active unit. Then add the restart and its warning to `roles/loop_host/tasks/repo.yml` by design D1 and D2. Verify S1 to S4 and `loop_host_checkouts_test.exs`. Oracle: a moved checkout or a setup that ran restarts an active unit once and a second converge does not; a stopped unit is enabled and not restarted; a failed restart is a `warning:` and exits 0. {tier: standard}

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
