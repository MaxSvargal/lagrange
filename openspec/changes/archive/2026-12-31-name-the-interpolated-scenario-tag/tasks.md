## 1. The cause in the finding

- [x] 1.1 Write `testing/FR-12288/S1` in `packages/gatehouse_openspec/test/gatehouse/open_spec/scenario_links_test.exs`, then name the interpolated tag in the unlinked finding of `packages/gatehouse_openspec/lib/gatehouse/open_spec/scenario_links.ex`. {tokens: 10000} {tier: light}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/scenario_links_test.exs` is green.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/scenario_links.ex -- the finding leaves the interpolated tag out
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/scenario_links_test.exs -- "an unlinked scenario names the interpolated tag that begins as its id"
