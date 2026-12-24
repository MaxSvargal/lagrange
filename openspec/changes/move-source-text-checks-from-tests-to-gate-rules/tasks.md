## 1. Selection first (`testing/FR-1624`)

- [ ] 1.1 Write `testing/FR-1624/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/tree_listing_test.exs` over a fixture git project; S1 and S3 are red on the base, which selects a walker only by its closure and keys it without the listing. Then add the walker detection (`Settings` `walk:`, `Closure` `walkers`), the listing entry in the walker's key and the `listing:` option `Affected.since/2` passes to `Closure.affected_in/3`. {tier: standard}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/tests/closure.ex -- drop `by_listing/2` from the node branch of `affected_in/3`; S1 fails in node mode.
  Fault-injection plan: packages/gatehouse/lib/gatehouse/tests/closure.ex -- return `[]` from `listing/2`; S3 keeps the walker's pass after the addition and fails.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/tests/tree_listing_test.exs` green in the 178 lane gate's `step:affected`.

## 2. Declared rows in the source rules step (`testing/FR-1625`, `testing/FR-1626`)

- [ ] 2.1 After 1.1, write `testing/FR-1625/S2` first in `packages/gatehouse/test/gatehouse/source_rules/declared_test.exs`, then add `Gatehouse.SourceRules.Declared`, `Gatehouse.SourceRules.config_path/1`, the `declared:` key and module in `.gatehouse.exs`, and `tree:` in place of `paths:` for the Lagrange `:source_rules` step (`ops/lib/gates.ex`). Move the loop's async check: the rows `async_modules_alone` and `async_modules_shared` of `ops/declared_rules.exs`, and `packages/lagrange_loop/test/async_modules_test.exs` rewritten as `testing/FR-1625/S1` over fixture files. {tier: standard}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/source_rules/declared.ex -- ignore `only:`; S2 names the allowed file and fails.
  Fault-injection plan: ops/declared_rules.exs -- drop `unless:` from `async_modules_alone`; S1 names the module calling `File.cd!` and fails.
  Verify: both files green in the 178 lane gate's `step:affected`; `mix gatehouse.step source_rules` holds on the tree.
- [ ] 2.2 After 2.1, move five name checks into rows of `ops/declared_rules.exs` (`engine_one_hash`, `gemini_host`, `hosting_names_no_product`, `package_names_no_repo_path`, `package_names_no_product_app`) and rewrite their tests as fixture tests of the rows: `packages/lagrange_engine/test/lagrange/engine/key_test.exs`, `packages/lagrange_model_access/test/lagrange_media/providers/gemini_endpoint_test.exs`, `packages/lagrange_hosting/test/lagrange/hosting/boundary_test.exs` and the two `ops/test/promoted/split_the_framework_into_its_own_repo/package_names_no_*_test.exs`; drop the three `ops/baselines/old_names.tsv` rows they no longer need.
  Fault-injection plan: ops/declared_rules.exs -- drop `exact: true` from `gemini_host`; the gemini test's last assertion fails.
  Fault-injection plan: ops/declared_rules.exs -- `\bapps\/` in place of the quoted form in `package_names_no_repo_path`; its test's second assertion fails.
  Verify: the five files green in the 178 lane gate's `step:affected`.
- [ ] 2.3 After 2.1, write `testing/FR-1626/S1` first in `packages/lagrange_test_kit/test/lagrange_test_kit/source_rules_test.exs`, then list `Gatehouse.SourceRules.Declared` in `lagrange_test_kit`'s `:gatehouse_source_rules`. {tier: standard}
  Fault-injection plan: packages/lagrange_test_kit/mix.exs -- leave the module out of the list; S1's first assertion fails.
  Verify: the file green in the 178 lane gate's `step:affected`.

## 3. Gates and the rest of the inventory

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate move-source-text-checks-from-tests-to-gate-rules --strict` and the 178 lane gate's `step:affected`, and record each moved check's seconds as a test before and the rows' share of `source_rules` after in design.md, Evidence. Verify each exits 0. {after: 2.3} {tokens: 10000} {tier: standard}
- [ ] 3.2 {no-behavior: rows moved by rule} Move the other inventory rows marked easy in design.md, Evidence item 4, one commit per group, each test rewritten as a fixture test of its row. Verify: the moved files green on 178 and `source_rules` holds. {after: 3.1} {tokens: 60000} {tier: standard}
