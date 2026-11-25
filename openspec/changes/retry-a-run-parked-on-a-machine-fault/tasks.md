## 1. The park's kind

- [x] 1.1 Write `coding-loop/FR-792/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/park_kind_test.exs`, with a stub gate script and repos built with git in a temp dir; S1 is red on the base, whose `ask` row has no `kind`. Then add `kind` to the run's ask in `Lagrange.Loop.Store`, set it at the harness park (`runner.ex:2225`), the base-conflict park (`runner.ex:1042`) and the coder's park (approval read on the base ref through `Gatehouse.OpenSpec.Approve`), and write it in `AskStream.asked/1` (design D1). Oracle: a kind taken from a regex over the ask text fails S1's third run, whose ask is the coder's own words. {tokens: 45000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/park_kind_test.exs` green, S1 red on the base.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- took the kind in `park_kept/6` from a regex over the ask text (`harness`, else `approv`, else agent) instead of `park_kind/3`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/park_kind_test.exs` -- "each machine park carries its kind" (`coding-loop/FR-792/S1`): its third run read `agent` for the stale approval. On the base both S1 and S2 were red (no `kind` on the run).

## 2. The steward's retry

- [ ] 2.1 After 1.1 and `coding-loop/FR-620`, write `coding-loop/FR-793/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/steward_retry_test.exs` with `Lagrange.Loop.Test.StewardCase` and a real git checkout. Then add `:retry` to `Policy`'s actions, a `check(%{action: :retry})` clause, `Actions.retry/2` and `HostActions.retry/2` (design D2 to D4), and the `retry` entry to `priv/steward.example.exs`. Oracle: a retry that answers with fixed text and merges nothing fails S1's branch assertion; a retry that skips the tree check retries S3. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/steward_retry_test.exs test/lagrange/loop/steward_policy_test.exs` green.
- [ ] 2.2 Write `coding-loop/FR-794/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/steward_retry_budget_test.exs`. Then add `retries_per_day` to `Policy`'s caps, the per-run count in the state file and the cap check in `Budget` (design D5), and read the day's cap in `Lagrange.Loop.MachineParks` (`steward_retries?/2`), where the watch decides that the steward retries nothing (SCR-002). Oracle: a cap read through the turn cap lets S2's third run through; a per-run count reset by each new ask row retries S1 a third time. {tokens: 35000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/steward_retry_budget_test.exs test/lagrange/loop/steward_budget_test.exs` green.

## 3. The watch

- [x] 3.1 After 1.1, write `coding-loop/FR-795/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/watch_machine_parks_test.exs`. Then make the watch list a change held only by machine parks as retrying, start it on a recorded `retry` decision or on a moved base when the steward is held or capped, and write the wait line (design D6). Oracle: a watch that starts any change on a moved base fails S2. {tokens: 45000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test mix test test/lagrange/loop/watch_machine_parks_test.exs` 8 passed, with `watch_deliver_test.exs` and the other watch files 55 passed. On the base 7 of 8 were red (the change never left `ran`, no wait line, no base on the park). The part "at its cap" needs the cap of task 2.2 (`scr/002`); no steward retries anything before it, and the watch then acts.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/machine_parks.ex` -- (a) an agent's run did not count; (b) the tries were not bounded; (c) a recorded answer did not count; (d) `wall_time` counted as a retry kind; (e) any base counted as moved; `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- (f) `park_kept/6` recorded no base.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/watch_machine_parks_test.exs` -- (a) `coding-loop/FR-795/S2`, (b) "a task's retries are bounded over its loops", (c) "a recorded answer keeps the park for its delivery", (d) "a gate stopped at its wall time is not retried unchanged", (e) "an unmoved base waits and says it retries", (f) "a machine park records the base its branch held".

## 4. A seat run's output

- [x] 4.1 Write `coding-loop/FR-796/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/gate_seat_output_test.exs` from the tail of a recorded seat log. Then add `:seat_output` and `:slot` to `Gate.parse/2` and the local rerun to the runner (design D7). Oracle: a rerun on the same seat keeps S1 a harness park. {tokens: 30000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/gate_seat_output_test.exs` green.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- reran a `:seat_output` check in `run_check/2` with the same options, no `route: false`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/gate_seat_output_test.exs` -- "the runner runs a seat output again here and resumes the coder" (`coding-loop/FR-796/S1`): the loop parked instead of converging. On the base, S1 and S2 parse tests were red (`:harness` for every seat fixture and the slot fixture).

## 5. The host's policy and figures

- [ ] 5.1 ORCHESTRATOR: after this change lands and dev1 is converged, add the entry `[id: "retry-machine-resher", action: :retry, repo: "resher", trigger: [row: "ask", kind: ["harness", "base_moved", "stale_approval"]], limits: [per_run: 2]]` and the cap `retries_per_day: 25` to the `lagrange_steward_policy` variable of the `loop_host` role and converge. Verify: `/etc/lagrange/steward.exs` holds both and `mix lagrange.loop steward --dry-run` names the entry. {tokens: 10000} {no-behavior: a host setting}
- [ ] 5.2 After a week, count from the stream the machine asks of `resher` per day and the retries per day in the decision log, and record both in `docs/agents/measurements.md` as `MEASURED <date>`, next to the 2026-11-23 figures of proposal.md. Verify: the row exists. {tokens: 10000} {no-behavior: a measurement}
- [ ] 5.3 Run `mix precommit` (Bash timeout 600000), `mix openspec.check` and `openspec validate retry-a-run-parked-on-a-machine-fault --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
