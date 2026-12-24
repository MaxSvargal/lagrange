## 1. The rule

- [ ] 1.1 Write `testing/FR-1279/S1` and `S2` first in `packages/gatehouse/test/gatehouse/source_rules/tmp_dir_tag_test.exs`; S1 is red on the base. Then add the pattern to `Gatehouse.SourceRules.TestHygiene` (design D1). Verify S1, S2 and `test_hygiene` tests. Oracle: a pattern that also matches `tmp_dir: x` fails S2. {tier: standard}
- [ ] 1.2 After 1.1, write `testing/FR-1280/S1` and `S2` first in the same file; S1 red on the base. Then add the ratchet row at 147 (design D2). Verify them.

## 2. The migration

- [ ] 2.1 After 1.2, replace the 147 tag lines with `tmp_dir: Gatehouse.Tests.TmpDir.run()` (BSD `sed -E` needs `[[:space:]]`, not `\s`), run each changed package's suite, lower the row to 0 and run the two-seed repro of the Why on `budget_test.exs:178`. {no-behavior: mechanical edit graded by the rule and the suites} {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate refuse-a-shared-tmp-dir-tag-in-package-tests --strict`. Verify each exits 0. {no-behavior: gate runs} {tier: standard}
