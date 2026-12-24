## 1. The opt-in switch

- [ ] 1.1 Write `testing/FR-1274/S1` and `testing/FR-1274/S2` first in `packages/gatehouse/test/gatehouse/source_rules/ash_way_opt_in_test.exs`; red while `rules/1` takes no `ash_way:` setting. Then read `ash_way: [rules:]` in `AshWay.rules/1` and build a new rule only when named. Verify S1, S2 and the existing AshWay cases in `project_rules_test.exs`. {tokens: 25000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules/ash_way.ex -- build every new rule whatever `rules:` lists
  Caught-by: packages/gatehouse/test/gatehouse/source_rules/ash_way_opt_in_test.exs -- a config with no `ash_way:` lists the two old rules only

## 2. The four rules

- [ ] 2.1 Write `testing/FR-1273/S1` and `testing/FR-1273/S3` first in `packages/gatehouse/test/gatehouse/source_rules/ash_way_bypass_test.exs` for `skip_authorization` and `hand_workers`; red while neither rule exists. Then add both as AST matchers over `only_in/6` with `exact: true`. Verify S1 for both rules and S3 for prose and strings. {tokens: 40000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules/ash_way.ex -- match `authorize?:` with any value instead of `false`
  Caught-by: packages/gatehouse/test/gatehouse/source_rules/ash_way_bypass_test.exs -- `authorize?: true` is not reported
- [ ] 2.2 Write `testing/FR-1273/S2` and `testing/FR-1273/S4` first in the same file for `hand_topics` and `lib_wall_clock`; red while neither rule exists. Then add both with `topic_files:` and `clock_files:` subtracted from the scan, and move the wall-clock call set to `Matchers.wall_clock/0` read by `LagrangeGen.TestHygiene` too. Verify S2, S4, and that `test_hygiene` cases in `project_rules_test.exs` still pass. {tokens: 45000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules/ash_way.ex -- scan the owner files too
  Caught-by: packages/gatehouse/test/gatehouse/source_rules/ash_way_bypass_test.exs -- the topic module's own broadcast is not reported

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate ship-more-ash-way-source-rules --strict`; run `mix gatehouse.openspec.check`. {tokens: 15000}
