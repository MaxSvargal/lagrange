## 1. Kits as move targets

- [x] 1.1 Write `verification/FR-1401/S1` and `S2` first in `packages/gatehouse/test/gatehouse/source_rules/test_integrity_kits_test.exs`; S1 is red on the base, which finds the support file weakened. Apply design D1 in `Gatehouse.SourceRules.TestIntegrity`. Verify S1, S2 and `test_integrity_test.exs`, `test_integrity_code_globs_test.exs` and `test_integrity_person_test.exs`. Fault-injection plan: in `packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex`, `origin_lines/3` leaves the kit files out of the counted lines; S1's first run returns the finding. Oracle: a move into a kit read as a loss. {tokens: 30000}
  Verified 2026-11-26 on lane/kittails-1126 (base land/mergewave5-1126 431f1b630): the code landed on main in 45073ada5 (`kit?/2`, `origins/5` with `{tests, kits}`, kit files counted by `added/1` only, `packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex:88` to `:280`); S1 is `test_integrity_kits_test.exs:37`, S2 is `:49`. The suites ran in the trains that carried 45073ada5, not in this lane.
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex -- origin_lines/3 left the kit files out of the counted lines
  Caught-by: packages/gatehouse/test/gatehouse/source_rules/test_integrity_kits_test.exs:37 (verification/FR-1401/S1)

## 2. Lagrange names its kits

- [x] 2.1 Add `integrity: [kits: ["packages/*/test_kit/**/*.ex"]]` under `source_rules:` in `.gatehouse.exs` (design D2). Verify `mix gatehouse.step test_integrity` passes on a branch that moves `Lagrange.Resource.Test.Isolation` and `Lagrange.Resource.Test.Transitions` into `packages/lagrange_resource/test_kit/`. {no-behavior: configuration} {tokens: 5000}
  Verified 2026-11-26 on lane/kittails-1126: `.gatehouse.exs:280` holds the key since 45073ada5, and the move it unblocked landed as bb6c745e3 ("Ship the isolation kit in lagrange_resource's"): both `isolation.ex` and `transitions.ex` are under `packages/lagrange_resource/test_kit/lagrange/test_kit/`, through the agent commit gate's `test_integrity`.

## 3. Gates

- [ ] 3.1 Run `openspec validate count-an-assertion-moved-into-a-test-kit --strict`, `mix gatehouse.openspec.check` and the lane gate. {no-behavior: gate runs} {tokens: 3000}
