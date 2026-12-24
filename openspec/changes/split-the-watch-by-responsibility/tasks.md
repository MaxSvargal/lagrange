## 1. Move without changing

- [ ] 1.1 Record the baseline: run `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test` and keep the count of tests, failures and skips. Verify: the counts are written in this task's commit message. {tokens: 4000} {no-behavior: a recorded baseline} {tier: standard}
- [ ] 1.2 Move `decide/2`, `rank/1`, `order/1` and their helpers into `Lagrange.Loop.Watch.StartRule`, and `gate_spend/2` and `prompt_adherence/2` into `Lagrange.Loop.Watch.Daily`, with delegates on `Watch`, by design D1. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test`: the same counts as 1.1. {tokens: 40000}
  Fault-injection plan: swap the priority and wait order in `StartRule.rank/1`; `watch_rank_test.exs` fails. Second: let `Daily.gate_spend/2` skip its day marker; `gate_spend_test.exs` fails on a second event.
  Oracle: `git diff --stat main -- packages/lagrange_loop/test` prints nothing, and `git grep -nE 'Ash\.|Git\.|System\.' packages/lagrange_loop/lib/lagrange/loop/watch/start_rule.ex` prints nothing.
- [ ] 1.3 Move the base reads and `approved/1` into `Lagrange.Loop.Watch.Base`, the ended-loop passes into `Lagrange.Loop.Watch.Ended`, and the loop and delivery launch into `Lagrange.Loop.Watch.Launch`, by design D1 and D2. Verify as in 1.2. {tokens: 50000}
  Fault-injection plan: drop the orphan limit's unit retry in `Ended`; `watch_orphan_test.exs` fails. Second: start a delivery with `:task` where `:unit` was asked in `Launch`; `watch_deliver_test.exs` fails.
  Oracle: no test file changes; `mix xref graph --source lib/lagrange/loop/watch/ended.ex --sink lib/lagrange/loop/watch.ex` finds no path, nor does it from `start_rule.ex`, `base.ex`, `launch.ex` or `daily.ex`; each of `@unit`, `@answer_unit`, `@restart` and `@passed` is defined in one file.
- [ ] 1.4 Measure: `wc -l` of `watch.ex` and each new file, written in design.md `## Evidence` beside the 2054 of 2026-11-24. Verify: `watch.ex` is under 800 lines. {tokens: 3000} {no-behavior: a measurement} {tier: standard}

## 2. Gates

- [ ] 2.1 Run `mix gatehouse.openspec.task_commit split-the-watch-by-responsibility --ticked` and `mix openspec.check`. Verify both green. {tokens: 6000} {no-behavior: gate runs} {tier: standard}
