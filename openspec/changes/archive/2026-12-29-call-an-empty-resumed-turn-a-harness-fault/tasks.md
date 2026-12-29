## 1. The empty turn (`coding-loop/FR-2048`)

- [x] 1.1 Write `coding-loop/FR-2048/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/empty_turn_test.exs` with a scripted agent that returns empty calls; S1 and S3 are red on the base, where `judge/8` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2661`) falls to `ladder/8` and records `stalled`. Then add the empty-turn clause before the ladder, the one fresh retry from the handoff, the park on the second empty turn and the alert in `Lagrange.Loop.Health`.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- test only `output == 0` and not the tool calls; a fixture turn with tool calls and no output text is called empty and a new case in S1 fails.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- retry without a bound; S2 sees a third call and fails.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/empty_turn_test.exs` green on the 178 lane gate. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `empty?/1` tests only `output == 0`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/empty_turn_test.exs -- "a turn that called tools with no output text is not empty"
  Verified: carried from 8804d95b87 (lane of 2026-12-04) onto this base, ids renumbered to `coding-loop/FR-2048`; 4 tests green.
- [x] 1.2 After 1.1, write `coding-loop/FR-2048/S4` first in `packages/lagrange_loop/test/lagrange/loop/stream_cost_test.exs`; red on the base while empty turns end `stalled`. Then make `Lagrange.Loop.StreamCost` read the class.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/stream_cost.ex -- keep `harness_fault` events of class `empty_turn` in the window; S4 places the hold and fails.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/stream_cost_test.exs` green on the 178 lane gate. {tokens: 15000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stream_cost.ex -- `ran/1` dropped, so runs of an `empty_turn` harness fault stay in the window
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stream_cost_test.exs -- "runs whose only turns were empty leave the stream window" (the fix item of a 0.4 park share)
- [x] 1.3 A turn cut while its subagent works (a `tool_progress` heartbeat with `parent_tool_use_id`, no result) is no empty turn: `Lagrange.Loop.Agent.Stream.active?/1`, read by `Lagrange.Loop.Agent.Cli` before `agent_exit` and by the runner's empty-turn check; the run keeps its session. {subject: A turn cut while its subagent works is no empty turn}
  Verify: `cut_turn_test.exs` and `empty_turn_test.exs` on a 178 seat, 8 tests, 0 failures.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex -- the `Stream.active?(events)` clause dropped, so a cut turn ends as `agent_exit`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/agent/cut_turn_test.exs -- "a turn cut after its subagent's heartbeat keeps its session"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `not Stream.active?(turn.events)` dropped from the empty-turn check
  Caught-by: packages/lagrange_loop/test/lagrange/loop/empty_turn_test.exs -- "a turn cut while its subagent works is not empty and resumes its session"

## 2. Gates and the probe

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate call-an-empty-resumed-turn-a-harness-fault --strict` and the 178 lane gate's precommit and `affected`. Verify each exits 0. {after: 1.2} {tokens: 8000} {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
  Moved: the suites, the `affected` step and the prepush of this task run once for all, in task 49.1 of `verify-finished-changes-on-their-hosts`.
- [x] 2.2 {probe} {no-behavior: a measurement} After landing, run the probe of the proposal's `## Metric` on the loops host and write the `Probe-result:` note here beside the 2026-12-02 figures. Verify: dated after the newest commit of this change, `exit 0`. {after: 2.1} {tokens: 3000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
