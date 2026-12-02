## 1. A seat checks its lock (target: 0 seat reds from the seat's own lock)

- [x] 1.1 First count, in the loop host's gate logs, routed runs that fell back after a seat's `lock mismatch`; keep the count in the task's verify line. Then write `deployment/FR-1619/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_lock_test.exs` (`:local_play`, stub `mix` on the path as `loop_host_lane_gate_env_test.exs` does), red on the base, which runs the gate after a failed fetch. Then add the stamp and the compare (design D1, D2). Verify on a seat that runs `:local_play` (see `run-the-local-play-tests-of-a-lane-diff-in-the-lane-gate`). Oracle: an entry that runs the gate after a failed fetch fails S1.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- the failed fetch is ignored; S1 finds the gate command ran.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_lock_test.exs` (`deployment/FR-1619/S1`).
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- the stamp is never written; S2 finds a fetch.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_lock_test.exs` (`deployment/FR-1619/S2`).
  Count: not read in the lane (the loop host's gate logs are not reachable from it); the orchestrator reads it before landing.

## 2. The run directory count is printed (target: the check host's count readable on every run)

- [x] 2.1 Test first: `deployment/FR-1620/S1` in `packages/lagrange_host/test/loop_host_lane_gate_lock_test.exs` with `TMPDIR` pointed at a fixture directory; red on the base, whose first line has no count. Then add the count (design D3). Verify as in 1.1, and after the check host's converge read the count from one lane gate's first line. Oracle: a count that recurses into the directories fails S1.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- the count reads `/tmp` instead of `TMPDIR`; S1 finds another count.
  Caught-by: `packages/lagrange_host/test/loop_host_lane_gate_lock_test.exs` (`deployment/FR-1620/S1`).
  Check host read: not done in the lane (needs the check host's converge); the orchestrator reads it after landing.

## 3. Gates

- [ ] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate check-a-lane-gate-seats-lock-and-count-its-run-directories --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs}
