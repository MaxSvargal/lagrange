## 1. A fix line for every kind

- [x] 1.1 Write `verification/FR-12282/S1` and `S2` in `packages/gatehouse_openspec/test/gatehouse/open_spec/refusal_fix_test.exs`, then give `change metadata` a key and every other kind a default in `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.status.ex`, with their rows in `packages/gatehouse/priv/refusal_fixes.tsv`. {tokens: 10000} {tier: light}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/refusal_fix_test.exs` is green.
  Fault-injection: packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.status.ex -- the key of `change metadata` and the default removed
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/refusal_fix_test.exs -- "a metadata finding ends the status list with its fix line" and "every kind of finding of the status check has a fix line"
