## 1. One action per trigger

- [x] 1.1 Write `coding-loop/FR-1881/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/steward_one_action_test.exs` with `Lagrange.Loop.Test.StewardCase` and `Lagrange.Loop.Test.StewardFake`; S1 is red on the base, which answers the ask by both entries. Then add the lookup of design D1 (`taken_by/4`) to `consider/3` in `Lagrange.Loop.Steward`. Fault-injection plan: count an `escalated` value as taken; S2 fails on the second entry never answering. Second: take the trigger for any entry, the pair's own included; S1 fails on the first entry's answer. Oracle: a steward that skips only within one pass fails S1's shadow assertion, which reads the saved state. {tokens: 20000}
  Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/steward_one_action_test.exs test/lagrange/loop/steward_shadow_test.exs test/lagrange/loop/steward_act_or_say_why_test.exs --max-cases 2` green (on the 178 lane gate).

## 2. An already decided ask is a skip

- [x] 2.1 Write `coding-loop/FR-1882/S1` first in the same file with four asks and a fake `answer` reply `{:error, "already decided by ..."}`; red on the base, which backs off before the fourth ask. Then add the `skipped:` branch of design D2 to `act/7` in `Lagrange.Loop.Steward`. Fault-injection plan: keep `Budget.tried/5` in the branch; S1 fails on the state's `tries`. Second: leave `done` unset; the second pass calls the verb again and S1 fails. Oracle: a steward that drops the result row fails S1's four result rows. {tokens: 15000}
  Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/steward_one_action_test.exs test/lagrange/loop/steward_budget_test.exs --max-cases 2` green (on the 178 lane gate).

## 3. A shadow pass with an unwritable log

- [x] 3.1 Write `coding-loop/FR-1883/S1` first in the same file with the log under a directory of mode `0o555`; red on the base, which tries the log per record and has no note. Then add `shadow_log/1` of design D3 to `run/1` and `pass/1` of `Lagrange.Loop.Steward`, the `:none` clause of `Lagrange.Loop.Steward.Audit.shadow/2` and the type in `Lagrange.Loop.Steward.Shadow`. Fault-injection plan: probe per repository pass instead of per run; a policy of two repositories prints two notes (S1's one-note assertion on a one-repository run still holds, so the oracle below catches it). Second: keep the log path and rescue per record; S1 fails on `log == :none`. Oracle: a probe that creates the log file fails S1's `refute File.exists?`. {tokens: 15000}
  Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/steward_one_action_test.exs test/lagrange/loop/steward_shadow_test.exs --max-cases 2` green (on the 178 lane gate).

## 4. Gates

- [ ] 4.1 Run the 178 lane gate (`step:affected`, then `precommit`), `mix openspec.check` and `openspec validate give-each-steward-trigger-one-action --strict`. Verify each exits 0, a precommit red on `loop.rehearsal` alone aside. {no-behavior: gate runs; no logic} {tokens: 6000} {tier: standard}
