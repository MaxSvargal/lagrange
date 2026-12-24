## 1. The rule

- [ ] 1.1 Write `gates/FR-1585/S1` to `S3` first in `ops/test/gates/product_names_test.exs` over a fixture tree; red today. Then add `product_words` to `.gatehouse.exs` and `ops/lib/gates/source_rules/product_names.ex` (design D1, D2, D3), registered beside `Ops.Gates.SourceRules.OldNames`. Verify the file passes. {tokens: 35000} {tier: standard}
  Fault-injection plan: ops/lib/gates/source_rules/product_names.ex -- the word match without word bounds: S1 fails on `Studious` in the fixture
  Oracle: a rule that never fails passes S2 and fails S1.

## 2. The baseline

- [ ] 2.1 Generate `ops/baselines/product_names.tsv` from today's findings with reasons, move the package rows out of `ops/baselines/old_names.tsv`, and point `engine_names_no_product_word` in `ops/lib/gates/source_rules/core.ex` at the list. Verify `mix precommit` reports no `product_names` or `old_names_rows` finding on the tree. {after: 1.1} {no-behavior: baseline data} {tokens: 25000} {tier: standard}

## 3. Gates

- [ ] 3.1 Run the lane gate and `mix openspec.check`. Verify each exits 0. {after: 2.1} {no-behavior: gate runs} {tokens: 5000} {tier: standard}
