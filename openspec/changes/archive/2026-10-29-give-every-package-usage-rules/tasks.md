## 1. Usage rules

- [x] 1.1 The gate step over `packages/*/lib`. Verify: tests keyed `testing/FR-294/S1`, `S2`; oracle: the eleven package names on today's tree.
  - Decided 2026-10-29: two rules in `source_rules` (`Ops.Gates.SourceRules.UsageRules`: `package_usage_rules`, `dsl_cheat_sheets`), as the design's reuse record names; the step's paths gain `packages/*/{mix.exs,usage-rules.md}`. The oracle on today's tree is ten, not eleven: `lagrange_fonts` has no `lib/`, there is no media package, and the split added `lagrange_billing` and `lagrange_storage`.
- [x] 1.2 `usage-rules.md` for the eleven packages. Verify: the step passes; axonn's `mix usage_rules.sync` lists them. {no-behavior: docs}
  - Decided 2026-10-29: the ten packages the rule names get one, each also listed in its hex `files:` so a hex consumer's `usage_rules` finds it.
  - Operator: axonn's `mix usage_rules.sync` was not run from this lane (it writes axonn's tree, which another lane holds); axonn's `usage_rules: [~r/^lagrange_/]` picks up any dep with a root `usage-rules.md`.
