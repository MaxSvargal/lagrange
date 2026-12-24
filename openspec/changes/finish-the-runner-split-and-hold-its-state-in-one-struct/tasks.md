## 1. Place the rest and state the state

- [ ] 1.1 Record the baseline on the tree after `split-the-runner-by-responsibility`: run `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test` and keep the count of tests, failures and skips. Verify: the counts are written in this task's commit message. {tokens: 4000} {no-behavior: a recorded baseline} {tier: standard}
- [ ] 1.2 Move the slot of a loop and of an answer into `Lagrange.Loop.Runner.Slot`, and the check, its reuse, the unmoved red and the person reds into `Lagrange.Loop.Runner.Check`, by design D1. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test`: the same counts as 1.1. {tokens: 45000}
  Fault-injection plan: reuse a recorded red of exit 75 in `Check`; `red_reuse_test.exs` fails. Second: record `slot_timeout` in place of `answer_slot_timeout` in `Slot.take/4`; `parked_slot_test.exs` or `answer_worktree_test.exs` fails.
  Oracle: `git diff --stat main -- packages/lagrange_loop/test` prints nothing.
- [ ] 1.3 Add `Lagrange.Loop.Runner.State` by design D1 and build it in `State.loop/5`, `State.answer/4` and `State.event/2` in place of the three map literals and the two-key maps. Verify as in 1.2, and `git grep -n 'Runner\.' packages/lagrange_loop/test` finds no test that builds the state by hand. {tokens: 40000}
  Fault-injection plan: give `land` the default `false`; `finish_test.exs` or `reviewer_turn_test.exs` fails. Second: give `started` the default `1`; `restart_session_test.exs` fails.
  Oracle: no test file changes; a key outside the struct fails to compile where an update is written as `%State{st | key: ...}`.
- [ ] 1.4 Replace each `Map.get(st, :key, default)`, `Map.put(st, :key, ...)`, `Map.merge(st, ...)`, `Map.update(st, ...)` and `st[:key]` on the state with struct access and update. Verify as in 1.2. {tokens: 30000}
  Fault-injection plan: read `st.base_conflicts` as `nil` where it was `MapSet.new()`; `base_conflict_rule_test.exs` fails.
  Oracle: `git grep -nE 'Map\.(get|put|merge|update)\(st[,)]|st\[:' packages/lagrange_loop/lib/lagrange/loop/runner*` prints nothing.
- [ ] 1.5 Measure: `wc -l` of `runner.ex` and each `runner/*.ex`, written in design.md `## Evidence` beside the 3533 of 2026-11-24. Verify: `runner.ex` is under 1000 lines. {tokens: 3000} {no-behavior: a measurement} {tier: standard}

## 2. Gates

- [ ] 2.1 Run `mix gatehouse.openspec.task_commit finish-the-runner-split-and-hold-its-state-in-one-struct --ticked` and `mix openspec.check`. Verify both green. {tokens: 6000} {no-behavior: gate runs} {tier: standard}
