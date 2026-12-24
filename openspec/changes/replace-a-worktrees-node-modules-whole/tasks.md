## 1. Behaviour (`testing/FR-2068`)

- [ ] 1.1 Write `testing/FR-2068/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_node_modules_test.exs`; both are red on the base (S1 the production `File.Error` "file already exists", S2 a `MatchError` from the fallback copy). Then build the clone aside and rename it in, keep a concurrent winner, and turn a failed copy or rename into a note (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex`, design D1 to D3). {tokens: 40000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/lane_new_node_modules_test.exs test/lane_new_test.exs test/gatehouse/open_spec/lane_new_warm_test.exs` and `cd packages/lagrange_loop && mix test test/lagrange/loop/worktree_test.exs` green.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:342 -- the base's in-place `File.rm_rf!(target)` then `copy(source, target)` in place of `replace/2`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_node_modules_test.exs:27 -- S1 raised `File.Error` "file already exists" and S2 a `MatchError`

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate replace-a-worktrees-node-modules-whole --strict`, and the precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}

## 3. Evidence

- [ ] 3.1 {no-behavior: record} After the deploy, record in design.md, `## Evidence`, with `MEASURED <date>`, the count on host 178 over 7 days of `worktree_failed` events whose reason names `node_modules`; target 0. {tokens: 5000} {tier: standard}
