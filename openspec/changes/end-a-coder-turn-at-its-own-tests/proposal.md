## Why

The owner, 2026-12-06 (translated): "28 tasks a day ... raise it, without more hardware or paid accounts; aim for hundreds of closed tasks", and on the proposals of that day: "I approve everything proposed, implement it."

The orchestrator measured the RESHER loop on 178 on 2026-12-06 (`mix lagrange.loop metrics`, `status`, `metrics --waste`):

- Gate time on 2026-12-05: green 5.2 h, red_agent 13.7 h, harness 2.8 h, capped 0.4 h; 77% of gate time was not green, and 54% of 37 coder turns made no edit.
- Share of turn wall spent waiting, per change: 230 83%, 231 89%, 237 86%, 235 74%, 152 74%, 242 67%, 08 62%.
- The ten costliest coder sessions: 284 to 656 rounds, the first edit after round 7 to 82, 5 to 176 polls, 8 to 30 M weighted tokens each.

Three mechanisms cause it:

- The full gate still runs in the slot after each turn unless a loop sets `task_gate: :async` (`packages/lagrange_loop/lib/lagrange/loop/config.ex:94` on baca39ef6, default `:sync`; `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2938` `async_gate?/1`). The Lagrange loop sets it (`./.gatehouse.exs:204`); RESHER runs the default, so every red_agent hour of its gate held a turn slot and every in-session repair waited on another full gate.
- The coder is told to wait on a gate: the system prompt names `mix gatehouse.heavy wait ID` twice (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:27` and `:60`), and the turn-waits refusals of `sleep`, `until` and `while true` point at it (`packages/lagrange_loop/priv/hooks/turn-waits.rules:9`, `:10`, `:12`).
- The round cap of `coding-loop/FR-1650` is derived from the budget, `session_tokens * soft_share / 8000` (`packages/lagrange_loop/lib/lagrange/loop/config.ex:301`): 22 rounds at the 220k default, 100 at a 1M budget, so a no-edit turn on a large budget reads for 110 rounds before it halts, the first edits at round 82 above.

## What Changes

- **`coding-loop/FR-2063`: a coder turn ends at its own tests; the full gate runs off the turn by default.** `task_gate:` defaults to `:async`, the guards-then-commit path of `coding-loop/FR-2026`, so every loop that names no mode (RESHER among them) stops holding a slot for the full gate. `:sync` runs only where a loop names it; deleting it with the 92 tests that specify its in-slot behaviour is task 3.1.
- **`coding-loop/FR-2066`: a coder turn never polls a gate.** A `gate-poll` turn-waits rule refuses `mix gatehouse.heavy` and `mix gatehouse.passed` and tells the coder to end the turn; no refusal and no prompt line names a way to wait on a gate.
- **`coding-loop/FR-2067`: a red task commit leads the next turn with its failure text.** The red's findings reach the change's next prompt with "fix these findings first" and each finding's failure text kept line by line up to 2000 characters, not cut to one 300-character line.
- **`coding-loop/FR-2068`: the round cap is a fixed 22 rounds and each turn records `first_edit_round`.** `make-coder-sessions-cheap-and-quiet`'s `coding-loop/FR-1650` text is hotfixed to the fixed default.

## Supersedes

- The `:sync` default of `task_gate:` (`check-each-task-commit-off-the-slot` built `:async` as an opt-in).
- The derived `idle_rounds:` default of `coding-loop/FR-1650` (`make-coder-sessions-cheap-and-quiet`, hotfixed).
- The `mix gatehouse.heavy wait ID` advice of `coding-loop/FR-481` in a coder turn (`stop-waiting-inside-a-coder-turn`); lanes keep it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2063`, `coding-loop/FR-2066`, `coding-loop/FR-2067` and `coding-loop/FR-2068` added.

## Non-Goals

- Where the off-slot gate runs and at what priority (`build-and-test-only-on-the-check-host`), the train's verdicts (`keep-checks-from-holding-anyone`).
- The fix-task-and-revert ladder of `coding-loop/FR-2027` beyond the prompt text; its tasks stay with `check-each-task-commit-off-the-slot`.
- Dependency waits (M1, 79% of task time) and checkout prepares (M5).

## Consumers

- Lagrange: `packages/lagrange_loop`, app lagrange_loop (`Lagrange.Loop.Runner`, `Lagrange.Loop.Config`, `Lagrange.Loop.Prompt`, `Lagrange.Loop.TaskGate`, `Lagrange.Loop.Agent.Stream`), and the `lagrange-lane-protocol` skill of `packages/gatehouse_openspec`.
- RESHER, Axonn, Reelsberry: a loop config that names no `task_gate:` moves to the off-slot gate with the release; one that names `:sync` keeps the slot gate.

## Metric

`mix lagrange.loop metrics` on 178, a week after the release, against 2026-12-05:

- tool-wait share of turn wall (`wait`): under 20%, from 62% to 89% per change;
- red_agent gate hours: half of 13.7 h, none of them in a slot;
- no-edit coder turns (`no_edit` over `turns` of `gate_spend`): under 20%, from 54%.

## Impact

- `packages/lagrange_loop`: `config.ex`, `runner.ex`, `prompt.ex`, `task_gate.ex`, `agent/stream.ex`, `priv/hooks/turn-waits.rules`, and their tests.
- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`: the runner-commits branch.
- `.gatehouse.exs`: the `task_gate: :async` line goes; it is the default.
- `packages/lagrange_loop/test/support/loop_case.ex`: a case that names no `task_gate:` gets `:sync` until task 3.1.
