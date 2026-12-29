## 1. A refused session ends the turn at once (`coding-loop/FR-013`)

- [x] 1.1 Rewrite the in-place wait tests of `packages/lagrange_loop/test/lagrange/loop/subscription_limit_test.exs` (S1, S2, S3, S5, S7) for the new rule and write `packages/lagrange_loop/test/lagrange/loop/limit_refused_cli_test.exs` (S1 with a fake agent CLI that prints "You've hit your 5-hour limit" and exits 1; S6 the probe); they are red on the base, where the turn sleeps until the reset. Then delete the hold wait of `packages/lagrange_loop/lib/lagrange/loop/accounts.ex`, read plain limit lines as refusals in `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex`, park a refused coder run in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` and end a refused review without a question. Fault-injection plan: keep the sleep but bound it at limit_wait (caught by S1 of the fake CLI test, whose limit_wait is an hour); drop the plain-line reading (caught by S1, which then sees a harness fault); park the reviewer refusal as a person question (caught by S7, no person item). {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/subscription_limit_test.exs test/lagrange/loop/limit_refused_cli_test.exs` green (run on 178 as step:affected).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex -- plain limit lines no longer read as a refused result
  Caught-by: packages/lagrange_loop/test/lagrange/loop/limit_refused_cli_test.exs -- "a CLI that prints its limit line and exits ends the turn at once as refused"
  Verified: implemented in 19f0b1a611 on this base; both files green here on 2026-12-09.
- [x] 1.2 Write `coding-loop/FR-013/S6` in `packages/lagrange_loop/test/lagrange/loop/settle_test.exs` first, then add `Lagrange.Loop.Probe` (`packages/lagrange_loop/lib/lagrange/loop/probe.ex`), the `limit` class of `packages/lagrange_loop/lib/lagrange/loop/settle.ex` and the probe of `packages/lagrange_loop/lib/lagrange/loop/watch.ex`. Fault-injection plan: retry without the probe (caught by S6, first tick retries); probe on every tick (caught by S6, the tick with no refused run probes). {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/settle_test.exs` green (run on 178 as step:affected).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/settle.ex -- the probe runs on every tick, whether a refused run waits or not
  Caught-by: packages/lagrange_loop/test/lagrange/loop/settle_test.exs -- "coding-loop/FR-013/S6 no probe runs while no run waits on a limit refusal"
  Verified: implemented in 19f0b1a611 on this base; green here on 2026-12-09.

## 2. The host usage watch (`coding-loop/FR-1955`)

- [x] 2.1 Write `coding-loop/FR-1955/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/agent_share_test.exs` over fixture homes, a fake proc root and an injected unit reader; then add `Lagrange.Loop.AgentShare` (`packages/lagrange_loop/lib/lagrange/loop/agent_share.ex`), its health pass finding and the `lagrange_host` role's read ACL. Fault-injection plan: count a message once per content block (caught by S4); count records of every age (caught by S4); compare share against the loops' total instead of the window's (caught by S1). {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/agent_share_test.exs` green (run on 178 as step:affected).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent_share.ex -- a foreign workload is compared against three times its share
  Caught-by: packages/lagrange_loop/test/lagrange/loop/agent_share_test.exs -- "a foreign workload over its share is alerted with its unit, share, sessions and the loops' share"
  Verified: implemented in 4039155bdf on this base; green here on 2026-12-09.

## 3. One agent session scheduler per host (`coding-loop/FR-1954`)

- [x] 3.1 Write `coding-loop/FR-1954/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/agent_seat_test.exs`, then the seat store, the loops' reserved share in `Lagrange.Loop.Accounts` and the `lagrange-agent-seat` wrapper the `lagrange_host` role installs. Fault-injection plan: seat in arrival order after a refusal (caught by S2); let a foreign workload take the reserved seat (caught by S1); swallow the CLI's exit status (caught by S3). {tokens: 80000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/agent_seat_test.exs` green (run on 178 as step:affected).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent_seat.ex -- a foreign workload may take the reserved seats (first seat 0 for every workload)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/agent_seat_test.exs -- "a foreign workload waits for the loops' reserved seat while a loop turn takes it"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent_seat.ex -- a lane is seated while a loop turn waits (arrival order)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/agent_seat_test.exs -- "a refusal stops every seat until a probe is accepted, then the loops are seated first"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-agent-seat -- the CLI's exit status swallowed (`|| true`)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/agent_seat_test.exs -- "the wrapper runs the CLI with its arguments and input, keeps its status and frees the seat"
  Verified: `Lagrange.Loop.AgentSeat` keeps the store; `Accounts.turn` seats each turn as `loop` when the profile names `agent_seats`, and a refused turn stops new seats until `Probe.accepted?` clears them; the loop_host role installs the wrapper and the store when `lagrange_agent_seats` > 0 (default 0, off).

## 4. Gates

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate agent-sessions-never-stall-the-loops --strict`, and the 178 gate. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
