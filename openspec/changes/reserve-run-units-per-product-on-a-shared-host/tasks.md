## 1. Reserve and demand

- [ ] 1.1 Write `coding-loop/FR-532/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/run_demand_test.exs`; red with no `reserve_runs`. Then add `reserve_runs` to `Lagrange.Loop.Config` and `Lagrange.Loop.HostProfile` (a map by checkout name, design D5), the `run_demands` resource and migration of design D1, and the upsert in the watch tick. Verify S1 to S3 and the existing host profile tests. Fault-injection plan: read the `loop:` value before the profile entry; S1's reserve 3 fails. Oracle: counting every ready change as waiting, not only those held by the limit, passes S1 and fails S3.

## 2. Room

- [ ] 2.1 After 1.1, write `coding-loop/FR-533/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/run_reserve_test.exs`, `room/1` as a pure function over demand rows and S1 as two watches over one database with a stubbed `systemctl`; red with no reserve. Then attribute units by loop row (design D2) and subtract the held reserves of design D3 in `Watch.room/1`, with the wait reason. Verify S1 to S5 and the `coding-loop/FR-321` tests. Fault-injection plan: drop the `waiting > 0` guard; S2 starts 1, not 4, and fails. Oracle: a watch that also subtracts its own reserve passes S2 to S5, where the deciding watch reserves 0, and fails S1, where `resher` starts none.

## 3. Status

- [ ] 3.1 After 2.1, write `coding-loop/FR-534/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/run_reserve_status_test.exs`; red with no rows. Then add the rows to `status` and `limits`. Verify S1, S2 and the existing `limits` output tests. Fault-injection plan: print the other product's waiting change ids; S1's no-change-name assertion fails. Oracle: a held column computed without the `waiting > 0` guard passes S2 and fails S1's `held 0`. {tier: standard}

## 4. Host

- [ ] 4.1 Write `deployment/FR-427/S1` to `S3` first in `packages/lagrange_host/test/loop_host_reserve_runs_test.exs` over the `LoopHostCase` fixture; red with no key in the template. Then add `reserve_runs` to `host_profile.exs.j2` and the sum check before the profile write. Verify S1 to S3 and `loop_host_accounts_test.exs`. Fault-injection plan: write the check after the profile; S2's unchanged-profile assertion fails. Oracle: a template that writes an empty map passes S1 and fails S3. {tier: standard}
- [ ] 4.2 {person: person/001-set-the-resher-reserve-on-dev1.md} Set `reserve_runs: 3` on the `resher` row of `lagrange_loop_repos` in dev1's host repo and converge dev1. Verify `mix lagrange.loop status` in the `resher` checkout on dev1 prints `resher: reserve 3 (profile)`. {no-behavior: an inventory value on a real host; the logic is graded by 1.1 to 4.1}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate reserve-run-units-per-product-on-a-shared-host --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: gate}
