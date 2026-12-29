## 1. Claim lock (target: no lane-gate entry ends with exit 1 from its claim lock)

- [x] 1.1 Test first: in `packages/lagrange_host/test/loop_host_lane_gate_claim_lock_test.exs` (stub seats, a stub `mkdir` that removes the claim lock once right after creating it, a stub `tr` that swaps the lock to a live pid after the dead pid was read) write `deployment/FR-1939/S1` to `S3`. Then in `lagrange-lane-gate` make `take_claim` remove a stale lock only under a removal lock after reading it again, claim again when the pid write fails or the lock names another pid, end with 75 at the bound, and make `release_claim` remove only its own lock. Oracle: on the base S1 exits 1 with `No such file or directory` and S2 finds L's lock removed and the gate run; S3 passes on the base and must stay green. Verify: in `packages/lagrange_host`, `mix test test/loop_host_lane_gate_claim_lock_test.exs` green, with `loop_host_lane_gate_hangup_test.exs` and `loop_host_lane_gate_queue_test.exs` (`--include local_play`).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- `break_claim` removes the lock on the dead pid it was given without reading the lock again; `deployment/FR-1939/S2` finds L's lock removed and the gate run.
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_claim_lock_test.exs -- (`deployment/FR-1939/S2`).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the base's unguarded `echo "$$" > "$claim_lock/pid"`; `deployment/FR-1939/S1` exits 1 with `No such file or directory`.
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_claim_lock_test.exs -- (`deployment/FR-1939/S1`).

## 2. Gates

- [x] 2.1 Run `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate make-the-lane-gate-claim-lock-race-free --strict`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
