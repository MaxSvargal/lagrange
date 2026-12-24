## 1. The template

- [ ] 1.1 Write `platform/FR-345/S1` to `S3` first in `packages/lagrange_gen/test/mix/tasks/items_pot_test.exs` over a fixture package; red today. Then add `packages/lagrange_gen/lib/mix/tasks/lagrange_gen.items.pot.ex` (design D1, D2, D3) with `--check`. Verify the file passes. {tokens: 25000} {tier: standard}
  Fault-injection plan: packages/lagrange_gen/lib/mix/tasks/lagrange_gen.items.pot.ex -- drop the settings' `describes`: S1 fails on the missing msgid
  Oracle: a writer that always reports current passes S1 and fails S2.

## 2. Packages and gate

- [ ] 2.1 Generate `packages/lagrange_ai/priv/gettext/integrations.pot` and `packages/lagrange_payments/priv/gettext/integrations.pot`, and run the writer with `--check` in the gettext step of `ops/lib/gates/runs.ex` for each package that ships items. Verify `mix precommit` passes and fails after an item summary is edited without regenerating. {after: 1.1} {no-behavior: generated templates and gate wiring} {tokens: 10000} {tier: standard}
- [ ] 2.2 Run the lane gate and `mix openspec.check`. Verify each exits 0. {after: 2.1} {no-behavior: gate runs} {tokens: 5000} {tier: standard}
