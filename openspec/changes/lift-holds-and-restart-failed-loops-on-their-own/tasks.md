## 1. Same-ask holds lift themselves

- [ ] 1.1 Write `coding-loop/FR-717/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/same_ask_lift_test.exs` over runs and holds built in the store; S1 is red on the base, where only `resume` lifts. Then re-read and lift in `Lagrange.Loop.Spend` from the watch tick. Oracle: a lift that counts runs by state alone keeps the hold of S1 while an answered run reads `waiting`. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/same_ask_lift_test.exs test/lagrange/loop/same_ask_test.exs` green, S1 red on the base.

## 2. Host failures restart on a healthy host

- [ ] 2.1 After 1.1, write `coding-loop/FR-718/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/host_failure_restart_test.exs`, then add the host check and the restart to `Lagrange.Loop.Steward`. Oracle: a restart on a timer alone restarts the loop of S1 while the agent CLI is still missing. {tokens: 80000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/host_failure_restart_test.exs` green.

## 3. Figures and gates

- [ ] 3.1 Before 1.1 lands, count on the RESHER and Lagrange watches the active same-ask holds with fewer than 3 waiting runs and the failed loops of class `env`, `load` or `harness` of the last 7 days, and record them under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the query are written here. {tokens: 15000} {no-behavior: a measurement}
- [ ] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate lift-holds-and-restart-failed-loops-on-their-own --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
