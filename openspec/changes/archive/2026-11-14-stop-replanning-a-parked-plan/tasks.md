## 1. The prompt inside its budget

- [x] 1.1 Write `coding-loop/FR-279/S1` first in `packages/lagrange_loop/test/lagrange/loop/prompt_budget_test.exs`; red while `Prompt.findings/2` lists every finding. Then bound the list in `packages/lagrange_loop/lib/lagrange/loop/prompt.ex` by design D1. Verify S1 and `handoff_test.exs`, `repair_test.exs`, `coder_prompt_test.exs` with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test`. {tokens: 20000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- findings/2 lists every finding uncut (the code before this task)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prompt_budget_test.exs -- a start check of 1360 findings opens the first prompt with a bounded list
- [x] 1.2 Write `coding-loop/FR-279/S2` first in the same file; red while the over-budget turn parks with "choose". Then add the blocked outcome to `Runner.overflowed` by D2. Verify S2, `soft_limit_test.exs` and `stopped_short_test.exs`. {tokens: 20000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- overflowed/7 reads only the note's blocked text (the code before this task)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prompt_budget_test.exs -- a first turn halted over the budget before any tool call parks blocked with the sizes

## 2. The watch

- [x] 2.1 Write `coding-loop/FR-280/S1` first in `packages/lagrange_loop/test/lagrange/loop/parked_plan_test.exs`; red while the tick plans the change again. Then pass `parked` from `Watch.tick/2` to `decide/2` by D3. Verify S1, `plan_approval_test.exs`, `priority_test.exs` and `watch_test.exs`. {tokens: 20000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- decide/2 counts only live plan loops (the code before this task)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/parked_plan_test.exs -- a change whose plan run is parked is not planned again and waits naming the run

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate stop-replanning-a-parked-plan --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
