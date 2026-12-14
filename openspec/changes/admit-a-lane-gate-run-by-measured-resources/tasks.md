## 1. The measured admission (`deployment/FR-9174`)

- [ ] 1.1 Write `deployment/FR-9174/S1` to `S5` first in `packages/lagrange_host/test/loop_host_lane_gate_measured_test.exs`, S5 a property over the `admission` verb; S1 to S4 are red on the base, where the CPU pressure 35.00 refuses and no memory pressure is read. Then `mem_full`, `idle_cores`, `cpu_due`, `memory_short` and `measured_busy` in `lagrange-lane-gate`, the cost test moved into `host_busy`, `weight_of` shared with the run's budget, `memory pressure` lines pausing the filler's unit, and `memory full avg10` in the `admission` facts. {tier: standard}
  Verify: `bash -n` and `shellcheck -S warning` on the script. The `:local_play` tier is held back on a converged host and on the seats (a `files:` run of the file on 178 excluded its 5 tests), so the scenarios were run against the script's `admission` verb in a scratch directory with a stub `nproc` of 64 and fixture readings: S1 admits at CPU pressure 35.00 and load 134; S2 refuses at `full avg10` 5.00; S3 refuses at 22.40 idle cores less 20 due and admits once the unit used 1500 CPU seconds; S4 refuses a lane precommit at 3.00 idle cores and admits a land one (class passed on a scratch copy, `admission` takes none); 150 random readings matched the S5 rule with no mismatch; memory 10239 MB refuses, 10240 MB admits. The file's tests run in the next `mix test.tiers` on a host that is not converged.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- `idle_cores` counts steal as idle (`d[5] + d[6] + d[9]`); the precommit of S3 is admitted.
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_measured_test.exs "stolen ticks and the cores still due to an admitted run hold a claim back" (deployment/FR-9174/S3)
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- `cpu_due` prints 0; the precommit of S3 is admitted.
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_measured_test.exs "stolen ticks and the cores still due to an admitted run hold a claim back" (deployment/FR-9174/S3)
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- `measured_busy` drops the memory pressure test; S2 starts the run and S5 admits at `full avg10` 5 and over.
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_measured_test.exs "memory pressure at the bound refuses before anything starts" (deployment/FR-9174/S2)

## 2. The role setting (`deployment/FR-9175`)

- [ ] 2.1 Write `deployment/FR-9175/S1` first in `packages/lagrange_host/test/loop_host_lane_gate_pressure_env_test.exs`. Then `lagrange_loop_lane_gate_mem_full_avg10` in the role defaults, its assert in `tasks/checkouts.yml` and its line in `templates/lane-gate.env.j2`. {tier: standard}
  Verify: the next `mix test.tiers` on a host that is not converged (`:local_play`, as 2.1's file; not run here).
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-gate.env.j2 -- drop the `LANE_GATE_MEM_FULL_AVG10` line; S1 finds no line (not run: no play runs on this host).
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_pressure_env_test.exs "the memory pressure bound renders and a bad one fails the play" (deployment/FR-9175/S1)

## 3. Gates

- [ ] 3.1 Run `mix openspec.check` and one `lagrange-lane-run lagrange precommit --wait 7000`. Verify each exits 0. {no-behavior: gate runs} {tier: gate}
