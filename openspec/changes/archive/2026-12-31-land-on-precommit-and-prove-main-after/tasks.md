## 1. The trunk pre-push reads the precommit (`testing/FR-1190`, `testing/FR-9158`, `testing/FR-1191`, `testing/FR-1286`)

- [x] 1.1 Write `testing/FR-9158/S1` to `S3` and `testing/FR-1191/S2` in `packages/gatehouse/test/gatehouse/passed_precommit_test.exs`, `testing/FR-1190/S5` in `packages/gatehouse/test/gatehouse/push_record_test.exs`, `testing/FR-1286/S5` in `alias_check_test.exs`, and move `testing/FR-1190/S1` and `S2` of `ops/test/pre_push_hook_test.exs` and the trunk cases of `push_record_test.exs` to `gatehouse.passed precommit`; red on the base. Then make the hook read `mix gatehouse.passed precommit` but for a range that removes a package (design D4), add the verdict and prepush reads to `mix gatehouse.passed precommit` (D1, D2), the dirty-tree record to `mix gatehouse.passed.record precommit` (D3), and `precommit` to `Gatehouse.AliasCheck`'s gates; update `docs/agents/gates.md`, `docs/agents/testing.md` and the package's `CHANGELOG.md`. Fault-injection plan: drop the verdict read (S1 red); make the hook read the prepush (S1 of `FR-1190` and the trunk cases red); never detect a removed package (S5 red). Oracle: a recorded `prepush` pass alone still lets a push through (S3). {tokens: 60000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/passed_precommit_test.exs test/gatehouse/push_record_test.exs test/gatehouse/alias_check_test.exs test/gatehouse/githooks_pre_push_tree_test.exs` and `cd ops && MIX_DEPS_PATH="$PWD/../deps" mix test test/pre_push_hook_test.exs test/pre_push_claim_refs_test.exs` green.
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.passed.ex -- dropped the verdict read in `mix gatehouse.passed precommit` (restored).
  Fault-injection: packages/gatehouse/priv/githooks/pre-push -- made the trunk hook read `gatehouse.passed prepush` (restored).
  Fault-injection: packages/gatehouse/priv/githooks/pre-push -- made `removes_package` always false (restored).
  Caught-by: packages/gatehouse/test/gatehouse/passed_precommit_test.exs -- `testing/FR-9158/S1` and `testing/FR-1191/S2`.
  Caught-by: packages/gatehouse/test/gatehouse/push_record_test.exs -- the trunk cases and `testing/FR-1190/S1`; `testing/FR-1190/S5`.

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check`, `openspec validate land-on-precommit-and-prove-main-after --strict` and `mix precommit`. Verify each exits 0. {tokens: 10000}
  Verify: `mix gatehouse.openspec.ids` 0 collisions, `mix gatehouse.openspec.check` exit 0, `openspec validate land-on-precommit-and-prove-main-after --strict` valid, `mix precommit` passed on tree c81657736708.
