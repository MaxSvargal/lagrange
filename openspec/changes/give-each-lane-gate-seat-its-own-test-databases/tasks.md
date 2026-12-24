## 1. The seat variables

- [ ] 1.1 Write `deployment/FR-540/S1` to `S3` first in `packages/lagrange_host/test/loop_host_lane_gate_seat_env_test.exs`, as a local play in the way of `loop_host_lane_gate_env_test.exs`, with a stub `mix` that logs `PARTITION_BASE` and `LANE_GATE_SEAT`. S1 is red on the base, which sets neither. Then add `LANE_GATE_SEAT_ENV` to `lane-gate.env.j2` and the `--setenv` lines of design D2 to `lagrange-lane-gate`. Oracle: setting the names before the static `env` fails S2. {tokens: 25000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_lane_gate_seat_env_test.exs test/loop_host_lane_gate_env_test.exs test/loop_host_lane_gate_test.exs` green.

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate give-each-lane-gate-seat-its-own-test-databases --strict`, then a prepush on the check host on the current main. Verify each exits 0. {after: 1.1} {tokens: 15000} {no-behavior: gate runs; no logic} {tier: standard}

## 3. The check host

- [ ] 3.1 After 2.1 lands, add `seat_env: [RESHER_TEST_PARTITION_BASE]` to the RESHER row of the check host's inventory and converge it. Verify `~/.config/lagrange/lane-gate-resher.env` on 178 has `LANE_GATE_SEAT_ENV='RESHER_TEST_PARTITION_BASE'`. {after: 2.1} {no-behavior: an inventory change; the logic is graded by 1.1} {tokens: 8000} {tier: standard}
- [ ] 3.2 After 3.1, record MEASURED in `docs/agents/measurements.md` over the next two RESHER prepush runs that held at the same time: the database names in `pg_stat_activity` of `resher-pg-test`, the peak connection count against `max_connections`, and the container's tmpfs use. Verify the row names the run ids and that no two runs shared a database. {after: 3.1} {no-behavior: a measurement} {tokens: 8000} {tier: standard}
