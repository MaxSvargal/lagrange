## 1. Every claim frees stale holders (target: no stale holder is counted as held)

- [ ] 1.1 Test first: `deployment/FR-1605/S1` to `S3` in `packages/lagrange_host/test/loop_host_lane_gate_hangup_test.exs` (`:local_play`, its `hold` and `ago` helpers). Then in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` add `attached_in` and `free_stale`, call `free_stale` after `reap_heavy` and on each queued retry (design D1), write the orphan mark for a gone session in `stale` (D2), and write and read the lock's `bound` (D3). Oracle: on main's script S1 runs on seat 2 with no SIGTERM, S2's second claim runs on seat 2, and S3 frees seat 1. Verify: `cd packages/lagrange_host && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/loop_host_lane_gate_hangup_test.exs --include local_play --max-cases 2` green, `deployment/FR-446/S1` to `S3` and `deployment/FR-448/S1` to `S3` among them. Built on lane/seatstale-1127 and checked by the shell harness of design.md Evidence 4. {tier: standard}
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- drop both `free_stale` calls; `deployment/FR-1605/S1` runs on seat 2.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_hangup_test.exs` (`deployment/FR-1605/S1`).
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- skip the orphan mark write in `stale`; `deployment/FR-1605/S2` finds no mark and the second claim runs on seat 2.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_hangup_test.exs` (`deployment/FR-1605/S2`).
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- ignore the lock's `bound`; `deployment/FR-1605/S3` frees seat 1.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_hangup_test.exs` (`deployment/FR-1605/S3`).

## 2. A holder whose run ended exits (target: no holder outlives its run by more than the grace)

- [ ] 2.1 Test first: `deployment/FR-1606/S1` and `S2` in the same file, with a `stuck` mode of the file's `systemd-run` stub (ignores SIGTERM, never returns once its command ended, records its pid as `UNIT.runner`). Then in `lagrange-lane-gate` make the watchdog send TERM a grace after `$lock/exit` appears and the TERM trap exit with that code (design D4), bound the stop and the wait for `systemd-run` in `cleanup` and KILL it (D5), and end the copier and the watchdog with their entry. Oracle: on main's script both scenarios never end, and the stuck `systemd-run` and a copier loop stay alive. Verify: the same file green. Built on lane/seatstale-1127 and checked by the shell harness of design.md Evidence 4. {tier: standard}
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- the watchdog never sends TERM on a recorded exit; `deployment/FR-1606/S1` never ends.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_hangup_test.exs` (`deployment/FR-1606/S1`).
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- drop the KILL of `systemd-run` after the bounded wait; `deployment/FR-1606/S2` never ends.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_hangup_test.exs` (`deployment/FR-1606/S2`).

## 3. Gates

- [ ] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate free-a-lane-gate-seat-whose-holder-outlived-its-run --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
