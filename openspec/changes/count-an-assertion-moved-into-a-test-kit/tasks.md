## 1. Kits as move targets

- [ ] 1.1 Write `verification/FR-1401/S1` and `S2` first in `packages/gatehouse/test/gatehouse/source_rules/test_integrity_kits_test.exs`; S1 is red on the base, which finds the support file weakened. Apply design D1 in `Gatehouse.SourceRules.TestIntegrity`. Verify S1, S2 and `test_integrity_test.exs`, `test_integrity_code_globs_test.exs` and `test_integrity_person_test.exs`. Fault-injection plan: in `packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex`, `origin_lines/3` leaves the kit files out of the counted lines; S1's first run returns the finding. Oracle: a move into a kit read as a loss. {tokens: 30000}

## 2. Lagrange names its kits

- [ ] 2.1 Add `integrity: [kits: ["packages/*/test_kit/**/*.ex"]]` under `source_rules:` in `.gatehouse.exs` (design D2). Verify `mix gatehouse.step test_integrity` passes on a branch that moves `Lagrange.Resource.Test.Isolation` and `Lagrange.Resource.Test.Transitions` into `packages/lagrange_resource/test_kit/`. {no-behavior: configuration} {tokens: 5000}

## 3. Gates

- [ ] 3.1 Run `openspec validate count-an-assertion-moved-into-a-test-kit --strict`, `mix gatehouse.openspec.check` and the lane gate. {no-behavior: gate runs} {tokens: 3000}
