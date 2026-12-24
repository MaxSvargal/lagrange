## 1. The card

- [ ] 1.1 Write `spec-process/FR-003/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/card_test.exs` with fixture changes under a tmp root; S1 to S4 are red on the base, where no `Card` module exists. Then add `Gatehouse.OpenSpec.Card.lint/2` in `packages/gatehouse_openspec/lib/gatehouse/open_spec/card.ex` and teach `Gatehouse.OpenSpec.Tasks` to read `writes`, `reads`, `proves`, `filled` and `CHANGE#ID` in `after`. Fault-injection plan: drop the cross-change edge from the cycle walk (caught by S3); accept a path that is neither on the base nor `new:` (caught by S2). {tokens: 45000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/card_test.exs` green.

## 2. The fill

- [ ] 2.1 {after: 1.1} Write `spec-process/FR-004/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/plan_card_fill_test.exs`, red on the base. Then make the plan run of `packages/lagrange_loop/lib/lagrange/loop/plan_run.ex` fill missing fields and write `{filled: ...}`, and make `packages/lagrange_loop/lib/lagrange/loop/plan_check.ex` report the lint's findings. Fault-injection plan: overwrite a person's `writes` (caught by S2); omit the `filled` mark (caught by S1). {tokens: 50000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/plan_card_fill_test.exs test/lagrange/loop/plan_approval_test.exs` green.

## 3. Figures and gates

- [ ] 3.1 {no-behavior: a measurement} After 2.1, run the lint over every open change of this repository and record the share of complete cards before and after one fill pass as `MEASURED <date>` in `docs/agents/measurements.md`. Verify: the two figures and the command are written there. {tokens: 15000} {tier: standard}
- [ ] 3.2 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate write-each-task-as-a-card --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
