## 1. The comparison

- [x] 1.1 Write `coding-loop/FR-1503/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/gate_route_wait_test.exs`, in the way of `gate_route_test.exs` (a stub remote command, scripted seat reports and a clock that does not sleep). S1 and S3 are red on the base, which runs the local gate at the first refusal. Then add the per-core comparison to `Lagrange.Loop.Gate.Route`, and the wait of design D3 to the refused paths of `gate.ex` and `staging.ex`. Oracle: comparing load against ceiling instead of load per core runs S1 locally (both seats are over their ceilings) and fails it; waiting on exit 255 fails S4. {tokens: 45000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_route_wait_test.exs test/lagrange/loop/gate_route_test.exs` green.

- [x] 1.2 Write `coding-loop/FR-1503/S5` first in `packages/gatehouse/test/mix/tasks/gatehouse_remote_test.exs` (a stub lane gate that refuses with exit 75) and `S6` in `gate_route_wait_test.exs` (a stub remote command that prints a compile error and exits 1); S5 is red on the base, which exits 1, and S6 is red while `gate.ex:227` says `refused`. Then pass the seat's status through in `Mix.Tasks.Gatehouse.Remote` and tell the two cases apart in `on_seat/5` by the `gatehouse.remote: SEAT refused` line. Update the `(exit 1)` assertion of the FR-729 refused test in `gate_route_test.exs` and its stub to exit 75. Oracle: telling them apart by the exit status alone sends S6, a compile error with exit 1, into the wait of S1 when a seat ever refuses with 1. {after: 1.1} {tokens: 30000}
  Verify: `cd packages/gatehouse && mix test test/mix/tasks/gatehouse_remote_test.exs` and `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_route_wait_test.exs test/lagrange/loop/gate_route_test.exs` green.

## 2. The profile key

- [x] 2.1 After 1.1, write the scenario of `route_wait: 0` first in `packages/lagrange_loop/test/lagrange/loop/host_profile_test.exs` (a refusal runs locally at once; a non-number is refused), then add `route_wait` to the keys of `HostProfile`. Oracle: ignoring `route_wait: 0` makes the refusal wait and fails the test. {after: 1.1} {tokens: 20000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/host_profile_test.exs` green.

## 3. Gates and the real host

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate compare-both-seats-load-per-core-before-a-refused-gate-falls-back --strict`. Verify each exits 0. {after: 2.1} {tokens: 15000} {no-behavior: gate runs; no logic} {tier: standard}
- [ ] 3.2 After 3.1 lands, count over 3 days of the loop host's route logs the fallbacks whose local load per core was over the refusing seat's, and record the count against the baseline in `docs/agents/measurements.md` as MEASURED with the window and the host names. Verify the row names both. {after: 3.1} {no-behavior: a measurement; the logic is graded by 1.1} {tokens: 10000} {tier: standard}
