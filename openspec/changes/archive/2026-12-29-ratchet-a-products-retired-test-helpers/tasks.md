## 1. The check (target: RESHER 219 task 1.0 reads `:retired` in `SuiteChecks.checks()`)

- [x] 1.1 Write `testing/FR-1838/S1` to `S4` first in `packages/gatehouse/test/gatehouse/tests/retired_helpers_test.exs`, over a fixture product in a tmp git repository with a base commit and a working tree (as `packages/gatehouse/test/gatehouse/ceiling_raise_test.exs` builds one). Red on the base: `:retired` is not a check. Then add `retired_helpers:` to `Gatehouse.Tests.Settings` (left out of the digest), `Gatehouse.Tests.RetiredHelpers` (matchers and counts, design D2) and the `:retired` findings in `SuiteChecks` (design D3). Fault-injection plan: count the whole tree only, skipping the per-file comparison with the base; S2 passes file B and fails. Second: count a commented row; S3 finds the `sign_in` call and fails. Third: drop the `first:` filter; a call with `:other_key` is counted and S1's count-only assertion fails. {tokens: 40000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/retired_helpers_test.exs test/gatehouse/tests/settings_test.exs` green.
  Verified 2026-12-11: 24 tests, 0 failures.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/retired_helpers.ex -- (1) `found/3` without `gained/4` (tree count only).
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/retired_helpers.ex -- (2) every listed entry active with a 0 row when its row is commented.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/retired_helpers.ex -- (3) `first?/2` always true.
  Caught-by: packages/gatehouse/test/gatehouse/tests/retired_helpers_test.exs -- (1) S1 and S2 fail, file B unnamed.
  Caught-by: packages/gatehouse/test/gatehouse/tests/retired_helpers_test.exs -- (2) S3 fails, the `sign_in` call found.
  Caught-by: packages/gatehouse/test/gatehouse/tests/retired_helpers_test.exs -- (3) S1 fails on the `:other_key` call and the `first: :other` table row fails.
- [x] 1.2 Add step `retired_helpers` to the product preset's precommit after `ceilings` and to the gate table (design D4), with a test in `packages/gatehouse/test/gatehouse/preset_test.exs` that the product precommit lists it and that it skips on a diff with no test file, no `.gatehouse.exs` and no `retired_helpers.ceiling`. Fault-injection plan: leave the step out of the preset; the preset test fails naming it. {tokens: 15000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/preset_test.exs` green.
  Verified 2026-12-11: 5 tests, 0 failures. The gate table: `Ops.Gates.preset_skips/0` names why Lagrange's own gate does not run the step.
  Fault-injection: packages/gatehouse/lib/gatehouse/preset.ex -- `:retired_helpers` left out of `@product_precommit`.
  Caught-by: packages/gatehouse/test/gatehouse/preset_test.exs -- the preset test fails, `["ceilings", "upstream_pins"]` against `["ceilings", "retired_helpers"]`.

## 2. Docs and gates

- [x] 2.1 Document `retired_helpers:` and `retired_helpers.ceiling` in `packages/gatehouse/README.md` (the `tests:` keys) and in `packages/lagrange_test_kit/guides/migrating-a-product.md` (how a product holds its old helpers while it moves). Verify `mix gatehouse.step doc_links` green. {no-behavior: docs}
  Verified 2026-12-11: `mix gatehouse.step doc_links` passed.
- [x] 2.2 Run `mix precommit` (Bash timeout 600000), `mix openspec.check` and `openspec validate ratchet-a-products-retired-test-helpers --strict`. Verify that each exits 0. {no-behavior: gate runs}
  Verified 2026-12-11: `mix precommit` on 1789f5676b was red on one step, `source_rules` (`no_root_walk` at `retired_helpers.ex:148`). `RetiredHelpers` now lists test files through `Gatehouse.SourceRules.listed/3`; then `mix gatehouse.step source_rules` passed, the 24 tests of 1.1 pass, and every other precommit step was green. `mix openspec.check` exited 0. `openspec validate ratchet-a-products-retired-test-helpers --strict` exited 0.
