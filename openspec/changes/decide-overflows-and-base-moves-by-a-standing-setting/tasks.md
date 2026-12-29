## 1. The setting

- [x] 1.1 Write a `Lagrange.Loop.Config` test first in `packages/lagrange_loop/test/lagrange/loop/standing_config_test.exs` for `loop: [standing:]`: unset reads every value as `:ask`, `reserve` defaults to `[:critical]` and `split_depth` to 2, and an unknown key or value is refused naming it; red while `Config` drops `standing:`. Then add the keys and their validation by design D1, and print the setting in `mix lagrange.loop status`. Verify the test and the existing `models_test.exs` and `status_test.exs`. Fault-injection plan: default `overflow` to `:split`; the unset case fails. Second: accept `reserve: [:huge]`; the refusal case fails. Oracle: a `Config` that refuses every `standing:` passes the refusal case and fails the unset and default cases. {tokens: 15000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/config.ex -- `overflow` defaults to `:split`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/standing_config_test.exs -- "unset, every decision is :ask with the default reserve and depth"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/config.ex -- `reserve: [:huge]` is accepted
  Caught-by: packages/lagrange_loop/test/lagrange/loop/standing_config_test.exs -- "an unknown key or value is refused naming it"

## 2. The split

- [x] 2.1 Write `coding-loop/FR-469/S1` to `S6` first in `packages/lagrange_loop/test/lagrange/loop/standing_split_test.exs`, with a scripted coder that overflows and a scripted planner; red while `Lagrange.Loop.Runner.overflowed/7` parks `choose` under the setting. Then add the planner turn of design D2 and its prompt in `Lagrange.Loop.Prompt`, check its diff and run `Lagrange.Loop.PlanCheck` on it, commit it as the runner with the next free ids from `Runner.subtasks/2`, record `decided_by: standing` and the summed estimate on the `overflow` event, append `standing_decided` through `Lagrange.Loop.AskStream`, run the subtasks in order with the kept diff on the first, tick the parent with its last subtask, and add the depth limit of D3 and the reserve of D5. Verify S1 to S6 and the existing `overflow_continue_test.exs` and `overflow_answer_test.exs`. Fault-injection plan: skip `PlanCheck` on the split; S3 commits and fails. Second: count depth from the subtask instead of the first split task; S5 runs a planner and fails. Oracle: a runner that splits every overflow into one subtask holding the whole rest passes S1's ask check and fails its estimate and S3. {tokens: 50000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `PlanCheck` is skipped on the split
  Caught-by: packages/lagrange_loop/test/lagrange/loop/standing_split_test.exs -- "a split the plan check refuses keeps the ask"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- depth is counted from the nearest split task instead of the first
  Caught-by: packages/lagrange_loop/test/lagrange/loop/standing_split_test.exs -- "a subtask past the depth keeps the ask"
- [x] 2.2 Write `coding-loop/FR-243/S1` and `S2` with no `standing:` in `packages/lagrange_loop/test/lagrange/loop/stopped_short_test.exs` and add one case under `standing: [overflow: :split]` that expects no ask; red while the case under the setting parks. Then route `split` and `choose` through 2.1's path only under the setting. Verify S1 and S2 and the new case. Fault-injection plan: route the `blocked` outcome through the split too; a blocked note in the new case splits and the test fails. Oracle: a runner that ignores the setting passes S1 and S2 and fails the new case. {tokens: 10000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the `blocked` outcome is routed through the standing split too
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stopped_short_test.exs -- "under standing: [overflow: :split] an overflow splits with no ask, an escalation still asks"

## 3. The merge

- [x] 3.1 Write `coding-loop/FR-470/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/standing_merge_test.exs`, with a fixture base and branch that conflict on `lib/a.ex` and a scripted coder; red while a conflict under the setting parks with no turn. Then, after `Lagrange.Loop.BaseRule.attempt/4` declines, leave the merge in progress, run the merge turn with the prompt of `coding-loop/FR-382`, apply its failure checks, run the commit gate on the merged tree, record `base_merged` with `resolved_by: agent` and the `standing_decided` row, key the attempt by change and base commit, and park reserved paths and radii with no turn by design D4 and D5. Verify S1 to S5 and the existing `base_conflict_rule_test.exs` and `answer_conflict_test.exs`. Fault-injection plan: skip the commit gate after the merge; S2 goes on and fails. Second: key the attempt by change alone; a new base commit in S4's sibling case parks and fails. Oracle: a runner that resets every conflicted merge passes S2 to S5 and fails S1. {tokens: 45000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the commit gate's result is ignored after the merge turn
  Caught-by: packages/lagrange_loop/test/lagrange/loop/standing_merge_test.exs -- "a red gate after the merge keeps the ask"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the merge attempt is keyed by change alone
  Caught-by: packages/lagrange_loop/test/lagrange/loop/standing_merge_test.exs -- "one attempt per base commit"
- [x] 3.2 Add the no-setting GIVEN to `coding-loop/FR-253/S3` in `packages/lagrange_loop/test/lagrange/loop/base_merge_test.exs` and a case under `standing: [base_moved: :merge]` where `BaseRule` answers first, expecting no coder turn; red while the merge turn runs before the rule. Then order the rule before the standing merge. Verify S1 to S4 and the new case. Fault-injection plan: try the standing merge before the rule; the new case records a coder turn and fails. Oracle: a runner that never tries the rule passes S3 and fails the new case. {tokens: 10000}
  Verify: 178 `precommit-step:affected` on 15e7ca936 ran `test/lagrange/loop/base_merge_test.exs` green, its new case "under base_moved: :merge a conflict a rule resolves is answered by the rule, with no merge turn" included; the order holds in `Runner.run_switched/3` (`by_rule/3` before `standing_merge/3`), and FR-253/S3 runs with no `standing:` setting.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `standing_merge/3` is tried before `by_rule/3`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/base_merge_test.exs -- "under base_moved: :merge a conflict a rule resolves is answered by the rule, with no merge turn"

## 4. The repository's setting

- [ ] 4.1 {person: person/001-set-the-standing-setting-in-this.md} Set the standing setting in this repository's `.gatehouse.exs` under `loop:`, commit it as a person, and run `mix lagrange.loop status` on the loop host. Verify the status prints the setting and `reserve: [:critical]`. {no-behavior: a person's settings edit; the logic is graded by 1.1 to 3.1}

## 5. Docs and skill

- [x] 5.1 Document `loop: [standing:]` in the `lagrange_loop` README's configuration table and the `mix lagrange.loop` moduledoc, and add the `standing_decided` row to the orchestrator skill's loop reference beside `rule_answered`. Verify `mix precommit`'s `package_surface` step passes. {no-behavior: docs and skill text} {tokens: 10000}

## 6. Gates

- [x] 6.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate decide-overflows-and-base-moves-by-a-standing-setting --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
