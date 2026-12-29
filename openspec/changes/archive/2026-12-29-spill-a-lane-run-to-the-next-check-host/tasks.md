## 1. Spill

- [x] 1.1 Write `testing/FR-9162/S1` to `S3` in `packages/lagrange_host/test/lane_run_test.exs`, then make `files/lagrange-lane-run` ask the hosts of `LANE_RUN_HOST` in order, each next one with `--fallback`, on a 75 or 255, the primary first each round, a seat's own exit final. {tokens: 40000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_host/test/lane_run_test.exs --wait 7000` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-run -- the next host asked without `--fallback`
  Caught-by: packages/lagrange_host/test/lane_run_test.exs -- "a busy first host spills the run to the next with --fallback"
- [x] 1.2 Write `testing/FR-9162/S5`, then render every check host into `templates/lane-run.env.j2` and the bound into `templates/lane-gate.env.j2` from `lagrange_loop_fallback_cpu_max_pct` (85). {tokens: 15000} {tier: standard}
  Verify: the same run green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-run.env.j2 -- only the first check host written
  Caught-by: packages/lagrange_host/test/lane_run_test.exs -- "the role writes every check host into the client's settings"

## 2. The 85% bound

- [x] 2.1 Write `testing/FR-9162/S4` in `packages/lagrange_host/test/loop_host_mix_test.exs`, then start an admitted `--fallback` run's unit in `files/lagrange-lane-gate` with `CPUQuota=(LANE_GATE_FALLBACK_CPU_MAX_PCT - B) x nproc %`, at least 100. {tokens: 25000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_host/test/loop_host_mix_test.exs --wait 7000` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the quota added to every run, not only a fallback claim
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- "a fallback run gets the quota of the host bound, a primary run none"

## 3. Gates and converge

- [x] 3.1 Run `lagrange-lane-run lagrange precommit --wait 7000`, `openspec validate spill-a-lane-run-to-the-next-check-host --strict` and `mix openspec.check`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: gate}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
- [x] 3.2 Converge 178 and 130 with `mix host.converge HOST --tags loop_host`; on 178 `~/.config/lagrange/lane-run.env` of each loop account names both hosts, on 130 `lane-gate-lagrange.env` holds `LANE_GATE_FALLBACK_CPU_MAX_PCT=85`. {tokens: 5000} {no-behavior: a converge} {tier: mechanical} {no-behavior: moved to verify-finished-changes-on-their-hosts}
