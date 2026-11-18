## 1. The date rule

- [x] 1.1 Write `verification/FR-1339/S1` and `S2` in `packages/gatehouse/test/gatehouse/source_rules/bespoke_date_test.exs`, then add `Gatehouse.SourceRules.BespokeDate`. Verify: the test, and the rule over Reelsberry's tree names its four files. {tokens: 30000}
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules/bespoke_date.ex -- match with `re/1` alone, without `code/1`
  Caught-by: packages/gatehouse/test/gatehouse/source_rules/bespoke_date_test.exs -- a moduledoc or a comment naming strftime is not a finding

## 2. The kit catalogue

- [x] 2.1 Write `verification/FR-1340/S1` and `verification/FR-1341/S1` in `packages/gatehouse/test/mix/tasks/gatehouse_kit_test.exs`, then add `Gatehouse.Kit`, `mix gatehouse.kit` and the `kit:` key. Verify: the test, and the catalogue over Axonn's kit globs lists its modules. {tokens: 40000}
  Fault-injection: packages/gatehouse/lib/gatehouse/kit.ex -- read every module's purpose as `""`
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_kit_test.exs -- the catalogue names each kit module, its components and its first paragraph

## 3. The skill

- [x] 3.1 Write `platform/FR-276/S1` and `S2` in `packages/lagrange_web_kit/test/lagrange_web_kit/ui_method_skill_test.exs`, then add `usage-rules/skills/ui-method/SKILL.md`, `usage-rules` in the package files, and the usage-rules and changelog lines. Verify: the test. {tokens: 30000}
  Fault-injection: packages/lagrange_web_kit/mix.exs -- drop `usage-rules` from the package files
  Caught-by: packages/lagrange_web_kit/test/lagrange_web_kit/ui_method_skill_test.exs -- the package ships the ui-method skill

