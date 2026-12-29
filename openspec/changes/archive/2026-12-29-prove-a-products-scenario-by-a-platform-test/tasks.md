## 1. Map

- [x] 1.1 Add `coverage:` to the `openspec:` settings and a reader for the two-column map; verify a malformed row is a finding naming its line.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/scenario_links.ex -- coverage_row/5 answered a row without two tab-separated columns with no finding
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/coverage_map_test.exs:91 -- "a malformed row is a finding naming its line"
- [x] 1.2 Count a row as a link in `ScenarioLinks` when `upstream_ids/1` of an upstream root holds its platform id; verify `verification/FR-1006/S1` and `S2`; oracle: with no `coverage:` setting, the product scenario is reported unlinked.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/scenario_links.ex -- find/1 left the covered scenarios out of the linked ids
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/coverage_map_test.exs:60 -- "a row naming a held platform scenario links the product scenario" (S1), and :77 for S2; the oracle is :69, "with no coverage setting the product scenario stays unlinked"

## 2. Broken rows

- [x] 2.1 Fail a row whose platform id is retired or whose product scenario is gone; verify `verification/FR-1007/S1` and `S3`; oracle: restoring the retired fixture scenario clears S1's finding.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/scenario_links.ex -- coverage_row/5 skipped the upstream check of the platform id, and in a second run the living check of the product scenario
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/coverage_map_test.exs:127 -- "a platform id the upstream no longer holds fails and unlinks" (S1, restoring the fixture clears it), and :164 "a row whose product scenario no living spec holds is stale" (S3)

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit` and `openspec validate prove-a-products-scenario-by-a-platform-test --strict`.
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
