## 1. The lag

- [ ] 1.1 Write `coding-loop/FR-721/S1` first in `packages/lagrange_loop/test/lagrange/loop/pin_lag_test.exs` over a fixture product whose lock pins a Lagrange fixture repository 112 commits behind its `green` ref; S1 is red on the base. Then read the lag in `Lagrange.Loop.Steward` and add it to `Lagrange.Loop.Steward.Metrics`. Oracle: a lag counted against `main` instead of `green` reads 113 when `main` is one commit past `green`. {tokens: 50000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/pin_lag_test.exs` green, S1 red on the base.

## 2. The raise

- [ ] 2.1 After 1.1, write `coding-loop/FR-722/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/pin_lag_raise_test.exs`, then let `Lagrange.Loop.PinBump` take a sha and start it from the steward past `pin_lag_max`. Oracle: a start without the open-raise check starts two raises in S2. {tokens: 80000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/pin_lag_raise_test.exs test/lagrange/loop/pin_bump_test.exs` green.

## 3. Figures and gates

- [ ] 3.1 Before 1.1 lands, record the pin lag of every product on dev1 and the check host behind Lagrange `green`, under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the command are written here. {tokens: 10000} {no-behavior: a measurement}
- [ ] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate raise-a-lagging-product-pin-from-the-steward --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
