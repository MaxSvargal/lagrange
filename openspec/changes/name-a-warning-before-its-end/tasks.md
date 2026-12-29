## 1. Behaviour

- [ ] 1.1 (`verification/FR-9153`) Write `verification/FR-9153/S1` and `S2` first in `packages/gatehouse/test/gatehouse/endings_test.exs`, red on the base. Then `Gatehouse.Endings.near/3` reads the windows and the debt row groups ending within `notice_days` (default 3, `Gatehouse.Bookkeeping`), `Gatehouse.Bookkeeping.Debt` adds one non-blocking finding per ending, and `ops/lib/gates.ex` gives `bookkeeping.debt` `warns: :report`. Fault-injection plan: shrink the window to `0..(days - 1)`; S1 fails. {tokens: 40000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/endings_test.exs test/gatehouse/bookkeeping_debt_test.exs test/gatehouse/step_warns_test.exs` green.
- [ ] 1.2 (`verification/FR-9154`) Write `verification/FR-9154/S1` in the same file, red on the base. Then `Gatehouse.Warns.today/1` adds `GATEHOUSE_WARNS_AHEAD` days (a knob of `Gatehouse.Config`), `Warns.option/3` and `Debt.findings/1` judge at it, and `lagrange-trainq`'s cheap check sets it to 1. Fault-injection plan: `today/1` ignores the days; S1 fails. {tokens: 20000} {tier: deep}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/endings_test.exs` green.
- [x] 1.3 (`coding-loop/FR-2240`) Write `coding-loop/FR-2240/S1` and `S2` first in `packages/lagrange_loop/test/name_a_warning_before_its_end_test.exs`, red on the base. Then `Lagrange.Loop.HealthPass.Endings` turns each ending of the `:main` checkout into an `ending:` finding, and `HealthPass.run/2` opens one direction per ending no direction names. Fault-injection plan: open a direction on every pass; S1 fails on the second pass. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/name_a_warning_before_its_end_test.exs test/lagrange/loop/health_pass_main_red_test.exs test/lagrange/loop/direction_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/endings.ex -- a direction is opened for every ending on every pass, named or not
  Caught-by: packages/lagrange_loop/test/name_a_warning_before_its_end_test.exs -- "a debt row and a warning near their end are alerts naming item, date and owner, each with one direction"

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate name-a-warning-before-its-end --strict`, and the precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
