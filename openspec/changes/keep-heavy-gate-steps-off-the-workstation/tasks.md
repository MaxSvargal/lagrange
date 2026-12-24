## 1. Split the precommit (`testing/FR-1447`)

- [ ] 1.1 Write `testing/FR-1447/S1` and `S2` first in `packages/gatehouse/test/gatehouse/precommit_local_steps_test.exs` with a host stub and an `ssh` stub; red on the base. Then read `heavy: [local_steps:]`, run those steps locally and the rest on the host (design D1, D2, D4). Verify the new test and the existing host precommit tests. Oracle: running a heavy step locally while the host stub answers fails S1. {tokens: 45000} {tier: standard}

## 2. Route heavy runs off the seat

- [ ] 2.1 After `route-heavy-runs-to-the-seat-that-finishes-first` task group 2 is on main, write `testing/FR-1447/S3` first in `packages/gatehouse/test/gatehouse/heavy_route_local_steps_test.exs`; red on the base. Then drop the local seat from the router's candidates when `local_steps` is set (design D3). Verify the file and the router tests. Oracle: keeping the local seat fails S3. {tokens: 20000} {tier: standard}

## 3. Settings and gates

- [ ] 3.1 {no-behavior: configuration} Set `heavy: [local_steps: [:compile, :format]]` on the Mac seat in `.gatehouse.exs`. Verify `mix precommit` on the Mac prints the host marks. {tokens: 5000} {tier: standard}
- [ ] 3.2 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate keep-heavy-gate-steps-off-the-workstation --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
