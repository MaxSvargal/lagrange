## 1. Same-ask holds lift themselves

- [x] 1.1 Write `coding-loop/FR-717/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/same_ask_lift_test.exs` over runs and holds built in the store; S1 is red on the base, where only `resume` lifts. Then re-read and lift in `Lagrange.Loop.Spend` from the watch tick. Oracle: a lift that counts runs by state alone keeps the hold of S1 while an answered run reads `waiting`. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/same_ask_lift_test.exs test/lagrange/loop/same_ask_test.exs` green, S1 red on the base.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/spend.ex -- `lift_same_ask/2` counts waiting runs by state alone, the decided ask left in.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/same_ask_lift_test.exs -- S1 "a hold whose runs ended lifts at the next tick" (the hold stays).
  Lane note (2026-12-12, lane lgretry-1212): the hold stores no ask shape, so the lift reads every shape of the change and lifts while none has 3 undecided waiting runs; a run waits undecided while it is `waiting` on an ask and no `ask:RUN` item holds a decision. The lift records one `hold_lifted` event with the count read. Distinct from `lift-a-hold-on-the-event-its-lift-condition-names` (lane lgholds-1212), which lifts the `--lifts` holds.

## 2. Host failures restart on a healthy host

- [x] 2.1 After 1.1, write `coding-loop/FR-718/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/host_failure_restart_test.exs`, then add the host check and the restart to `Lagrange.Loop.Steward`. Oracle: a restart on a timer alone restarts the loop of S1 while the agent CLI is still missing. {tokens: 80000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/host_failure_restart_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/failures.ex -- the host-class clause of `decide/3` removed, so a host failure retries on the time backoff alone.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/host_failure_restart_test.exs -- S1 "a missing agent CLI waits for the CLI" (a start at minute 16 with the CLI missing).
  Lane note (2026-12-12, lane lgretry-1212): each steward pass records `Lagrange.Loop.HostCheck.read/1` on its `steward_pass` event (agent CLI version, one-minute load per core, check host); the watch tick reads the passes and starts a failed loop of host class `env`, `load` or `harness` at the first pass after the failure that is green with 10 minutes of load under `load_per_core` since the failure or the last hot pass. A root with no recorded pass keeps the time backoff of `coding-loop/FR-570`, so a host with no steward still restarts its transient failures by itself. The check host reads as answering unless a `:check_host` reader is given: this host runs the gate itself.

## 3. Figures and gates

- [x] 3.1 Before 1.1 lands, count on the RESHER and Lagrange watches the active same-ask holds with fewer than 3 waiting runs and the failed loops of class `env`, `load` or `harness` of the last 7 days, and record them under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the query are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
- [x] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate lift-holds-and-restart-failed-loops-on-their-own --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
