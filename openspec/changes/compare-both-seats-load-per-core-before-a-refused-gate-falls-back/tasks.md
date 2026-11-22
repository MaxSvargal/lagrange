## 1. The comparison

- [ ] 1.1 Write `coding-loop/FR-755/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/gate_route_wait_test.exs`, in the way of `gate_route_test.exs` (a stub remote command, scripted seat reports and a clock that does not sleep). S1 and S3 are red on the base, which runs the local gate at the first refusal. Then add the per-core comparison to `Lagrange.Loop.Gate.Route`, and the wait of design D3 to the refused paths of `gate.ex` and `staging.ex`. Oracle: comparing load against ceiling instead of load per core runs S1 locally (both seats are over their ceilings) and fails it; waiting on exit 255 fails S4. {tokens: 45000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_route_wait_test.exs test/lagrange/loop/gate_route_test.exs` green.

## 2. The profile key

- [ ] 2.1 After 1.1, write the scenario of `route_wait: 0` first in `packages/lagrange_loop/test/lagrange/loop/host_profile_test.exs` (a refusal runs locally at once; a non-number is refused), then add `route_wait` to the keys of `HostProfile`. Oracle: ignoring `route_wait: 0` makes the refusal wait and fails the test. {after: 1.1} {tokens: 20000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/host_profile_test.exs` green.

## 3. Gates and the real host

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate compare-both-seats-load-per-core-before-a-refused-gate-falls-back --strict`. Verify each exits 0. {after: 2.1} {tokens: 15000} {no-behavior: gate runs; no logic}
- [ ] 3.2 After 3.1 lands, count over 3 days of the loop host's route logs the fallbacks whose local load per core was over the refusing seat's, and record the count against the baseline in `docs/agents/measurements.md` as MEASURED with the window and the host names. Verify the row names both. {after: 3.1} {no-behavior: a measurement; the logic is graded by 1.1} {tokens: 10000}
