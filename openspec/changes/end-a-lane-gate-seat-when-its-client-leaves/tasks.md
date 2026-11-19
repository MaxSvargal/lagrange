## 1. The session watch

- [ ] 1.1 Write `deployment/FR-433/S1` first in `packages/lagrange_host/test/loop_host_lane_gate_test.exs`, with `systemd-run` and the session process stubbed as the file's existing cases stub them; red on the base, where the seat stays held. Then add the watch of design D1 to `files/lagrange-lane-gate`. Oracle: a watch of the parent pid alone misses a killed `sshd` whose session shell lingers; a watch of the `sshd` alone misses a local run with no `sshd` ancestor. {tokens: 80000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_test.exs` green, S1 red on the base.

## 2. The limit and the ages

- [ ] 2.1 After 1.1, write `deployment/FR-434/S1`, `S2`, `deployment/FR-435/S1` and `S2` first in the same file, then add the limit of design D2, the duration log, the holder fields and the reclaim of D3, the `seats` command and the settings in `templates/lane-gate.env.j2`. Oracle: a limit set by `timeout` in the script, not on the unit, leaves the unit running after the script is killed. {tokens: 80000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_test.exs` green, the four scenarios red on the base.

## 3. Figures and gates

- [ ] 3.1 Before 1.1 lands, count from the seat logs and the hand-back refusals of the 7 days before the seat-hours held after the client left and the exit 75 refusals while a client was gone, and record them under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the command are written here. {tokens: 15000} {no-behavior: a measurement}
- [ ] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate end-a-lane-gate-seat-when-its-client-leaves --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
