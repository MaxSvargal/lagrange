## 1. Move

- [x] 1.1 The five near-identical rules into gatehouse, config as data. Verify: the moved tests pass in `packages/gatehouse`, and `mix precommit` reports the same findings on Lagrange before and after. {no-behavior: move}
  - Decided 2026-10-29: the five are `AshWay`, `OutsideCalls`, `StageKills`, `Telemetry` and the seam lookup `source_rules.ex` kept as `Gatehouse.SourceRules.seam/2`; each rule reads `source_rules:` in `.gatehouse.exs` (`lib:`, `tests:`, `seams:`, `http: {module, file}`, `stages: [runner:, supervisor:, stop:]`) and builds its rules in `rules/1`, so a test hands it a config. A rule whose key is absent checks nothing.
  - Decided 2026-10-29: the allow lists stay in each repo's `ops/seams.exs`, now named by `seams:`; a missing row reads as `[]` rather than raising.
  - Decided 2026-10-29: `Telemetry` scans the shared `lib:` globs; axonn's adoption lists any app it does not want scanned in its `telemetry_derived` row or keeps a local rule.
  - Before and after on Lagrange: 62 rules, the same 9 reported findings (all `hygiene_ceiling` overflows already on the tree), no hard finding. The moved `owner_lookup.ex` names the walk it looks for, so `owner_lookup_confined` permits it in `ops/seams.exs`.
- [x] 1.2 `owner_lookup` and `test_hygiene` shared core. Verify: same as 1.1. {no-behavior: move}
  - Decided 2026-10-29: `owner: [module:, file:, key:]` and `hygiene: [rows:, projects:, clock:, practices:, since:]`; the hygiene permits are rows of the seams file keyed by the rule's name. axonn's `data_case_declaration` rule and its uncounted product-app polls stay axonn's own (the escape hatch: a local rule beside the shared one).
- [x] 1.3 Gatehouse CHANGELOG Unreleased and usage rules. Verify: `mix precommit` passes. {no-behavior: docs}
