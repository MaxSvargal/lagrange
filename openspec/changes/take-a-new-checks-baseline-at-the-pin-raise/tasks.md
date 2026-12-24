## 1. The acceptance rule

- [ ] 1.1 Write `platform/FR-348/S1` to `S3` first in `packages/gatehouse/test/gatehouse/copies_baseline_raise_test.exs` over a fixture product repository with two commits of a fixture framework, as `copies_exemptions_test.exs` builds its rows; S1 is red today. Then add the optional `baseline/1` callback to `packages/gatehouse/lib/gatehouse/check.ex` (design D1), `Gatehouse.Baseline.taken_at_raise?/3` (design D3, D4), and call it in `row_findings/4` of `packages/gatehouse/lib/gatehouse/copies.ex`. Verify the file, `copies_test.exs` and `copies_exemptions_test.exs` pass. {tokens: 35000} {tier: standard}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/copies.ex -- accept any row naming the tree's pin without the check-age test: S3 fails because the row passes
  Oracle: a rule that skips the base-held test whenever the pin changed passes S1 and fails S3.

## 2. The upgrade step

- [ ] 2.1 Write `platform/FR-347/S1` to `S3` first in `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_baseline_test.exs`, as `lagrange_upgrade_test.exs` builds a fixture product and framework; S1 and S3 are red today. Then implement `baseline/1` in `Gatehouse.Copies` and add the `baselines` step to `finish/4` and `plan/3` of `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex` (design D2). Verify the file and `lagrange_upgrade_test.exs` pass. {after: 1.1} {tokens: 40000} {tier: standard}
  Fault-injection plan: packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex -- run the step after `precommit`: S1 fails because the precommit is red
  Oracle: a step that writes rows for every check passes S1 and fails S2.

## 3. Docs and gates

- [ ] 3.1 Name the step and the `pin:` annotation in `packages/gatehouse/usage-rules.md` and the upgrade's `@moduledoc`. Run the lane gate and `mix openspec.check`. Verify each exits 0. {after: 2.1} {no-behavior: documentation and gate runs} {tokens: 8000} {tier: standard}
