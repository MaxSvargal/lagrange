## 1. Tick before the gate (target: 0 runner task commits whose hook runs a precommit after a green gate)

- [ ] 1.1 Test first: `coding-loop/FR-1601/S1` in `packages/lagrange_loop/test/lagrange/loop/commit_tree_test.exs`, red on the base (the hook stub refuses the ticked tree and the run waits). Then tick before the gate in `checked/7` of `packages/lagrange_loop/lib/lagrange/loop/runner.ex` and write `tasks.md` back after it. Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/commit_tree_test.exs --max-cases 2` green (on 178: `precommit-step:affected`). Oracle: the base gates the unticked tree and fails S1. {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- the tick before the gate removed; S1 sees the hook refuse the ticked tree.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/commit_tree_test.exs` (`coding-loop/FR-1601/S1`).
- [ ] 1.2 Test: `coding-loop/FR-1601/S2` in the same file, a closing turn whose gate ends `environment`. Verify: the same command, green. Oracle: without the write-back after the gate, the kept ref ticks the task. {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- the write-back of `tasks.md` after the gate removed; S2 finds `- [x] 1.1` in the kept ref.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/commit_tree_test.exs` (`coding-loop/FR-1601/S2`).

## 2. Stable part (target: every stable-part commit is a gated tree)

- [ ] 2.1 Test first: `coding-loop/FR-1601/S3` in the same file, red on the base. Then call `add_subtask/4` before the stable part's gate in `stable/5`. Verify: the same command, green. Oracle: the base writes the subtask line after the gate and fails S3. {tier: standard}
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- `add_subtask/4` moved back after the gate; S3 finds no gated tree equal to the commit.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/commit_tree_test.exs` (`coding-loop/FR-1601/S3`).

## 3. Gates

- [ ] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate gate-the-tree-a-task-commit-records --strict`, and on 178 `lagrange-lane-gate lagrange precommit` and `precommit-step:affected`. Verify: each exits 0. {no-behavior: gate runs} {tier: standard}
