Approved by the operator on 2026-12-01 ("Fix this bug", translated, about the prepush that reran every suite on a spec-only push).

## 1. Keep the seat's passes

- [x] 1.1 Record every test key of the tree in the local pass store on a green routed or settled `prepush` of the tree this checkout holds, in `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex`; add `packages/gatehouse/test/gatehouse/remote_routed_test_passes_test.exs`. Verify: `cd packages/gatehouse && mix test test/gatehouse/remote_routed_test_passes_test.exs test/gatehouse/remote_routed_verdict_test.exs`. Oracle: `testing/FR-1642/S1` and `S2` pass, `testing/FR-1487` still passes. {tokens: 15000}
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/remote.ex -- both `keep_test_passes(root, tree)` calls replaced by `:ok`
  Caught-by: packages/gatehouse/test/gatehouse/remote_routed_test_passes_test.exs -- both FR-1642/S1 tests failed (no recorded pass for test/a_test.exs)

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate keep-a-seats-green-prepush-passes-here`. {tokens: 3000}
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/remote.ex -- replace both `keep_test_passes` calls in `Gatehouse.HeavyRun.Remote` with `:ok`; S1's two cases fail with no pass recorded.
  Caught-by: packages/gatehouse/test/gatehouse/remote_routed_test_passes_test.exs -- `testing/FR-1642/S1`.
