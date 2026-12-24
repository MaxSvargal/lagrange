## 1. The resolver (`coding-loop/FR-658`)

- [ ] 1.1 Write `coding-loop/FR-658/S1` and `S2` first in `ops/test/resolve_archive_test.exs` over a git fixture; red on the base. Then add `mix lagrange.land.resolve_archive` (design D1). Verify the new test. Oracle: taking the train's `tasks.md` whole instead of the 3-way merge fails S1. {tokens: 40000} {tier: standard}
- [ ] 1.2 After 1.1, call the resolver from `merge_main()` of `lagrange-prepush` before it aborts (design D2), with a case in `packages/lagrange_host/test/loop_host_prepush_test.exs` that runs the script on the S1 fixture. Verify that test and the script's shellcheck. Oracle: aborting before the resolver fails the case. {tokens: 25000}

## 2. Refresh before the start (`coding-loop/FR-659`)

- [ ] 2.1 Write `coding-loop/FR-659/S1` first in `ops/test/lagrange_land_refresh_test.exs` with a bare remote whose main moved and a stub rehearsal that writes records; red on the base. Then add the refresh to the lander's start path (design D3). Verify the file. Oracle: starting without the fetch of main fails S1. {tokens: 35000} {tier: standard}

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate merge-an-archived-change-over-a-moved-main --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
