## 1. The share per account

- [ ] 1.1 Write `coding-loop/FR-719/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/account_utilization_test.exs` over runs, holds and two accounts built in the store; S1 is red on the base. Then sample in `Lagrange.Loop.Steward`, read capacity from `Lagrange.Loop.Accounts`, and add the columns to `Lagrange.Loop.Steward.Metrics`. Oracle: a sampler that skips an account with no running turn records no `dev2` event in S1. {tokens: 80000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/account_utilization_test.exs test/lagrange/loop/metrics_steward_test.exs` green, S1 red on the base.

## 2. The item

- [ ] 2.1 After 1.1, write `coding-loop/FR-720/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/utilization_item_test.exs`, then open and close the keyed item from the steward. Oracle: an item opened on one low sample fires in S2. {tokens: 50000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/utilization_item_test.exs` green.

## 3. Figures and gates

- [ ] 3.1 Before 1.1 lands, record one day of busy turns per account on dev1 and dev2 from the run rows, under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the query are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard}
- [ ] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate measure-busy-turns-against-each-accounts-capacity --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
