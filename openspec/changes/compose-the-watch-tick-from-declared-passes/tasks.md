## 1. One pass shape

- [ ] 1.1 {tier: mechanical} {tokens: 4000} {no-behavior: a recorded baseline} Record the baseline: run `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test` and keep the counts of tests, failures and skips, and count the passes and lines of `watch.ex` on the starting tree. Verify: the counts are written in this task's commit message.
- [ ] 1.2 {tier: standard} {tokens: 45000} First write `packages/lagrange_loop/test/lagrange/loop/watch/pass_order_test.exs`, which pins the pass list, and `packages/lagrange_loop/test/lagrange/loop/watch/tick_held_test.exs`, which runs a tick on a held base. Then add `Lagrange.Loop.Watch.Pass` (`packages/lagrange_loop/lib/lagrange/loop/watch/pass.ex`), and make the tick in `packages/lagrange_loop/lib/lagrange/loop/watch.ex` a `reduce_while` over one ordered pass list, by design D1, D2 and D4, with adapters for passes held by other modules (D3). Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test`: the same counts as 1.1.
  Fault-injection plan: swap the claims-tend and limits passes in the list; `pass_order_test.exs` fails naming both. Second: let the base pass go on after a held base; `tick_held_test.exs` fails on a later pass's event.
  Oracle: `git diff --stat main -- packages/lagrange_loop/test` prints nothing, and `ticked/3` and `read_base/4` call no pass by name.
- [ ] 1.3 {tier: mechanical} {tokens: 40000} Move each pass still written in `watch.ex` into its own module under `packages/lagrange_loop/lib/lagrange/loop/watch/pass/`, implementing `Watch.Pass`. Verify as in 1.2.
  Oracle: no existing test file changes, and `mix xref graph --source lib/lagrange/loop/watch/pass --sink lib/lagrange/loop/watch.ex` finds no path.
- [ ] 1.4 {tier: standard} {tokens: 30000} Add one seam test per moved pass under `packages/lagrange_loop/test/lagrange/loop/watch/pass/`, each building only the context keys its pass names.
  Fault-injection plan: drop the duplicate-loop pass's stop call; `packages/lagrange_loop/test/lagrange/loop/watch/pass/duplicates_test.exs` fails on the live loop count.
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/watch` green.
- [ ] 1.5 {tier: mechanical} {tokens: 3000} {no-behavior: a measurement} Measure `wc -l` of `watch.ex` and the pass modules, written in design.md `## Evidence`. Verify: `watch.ex` is under 800 lines.

## 2. Gates

- [ ] 2.1 {tier: gate} {tokens: 6000} {no-behavior: gate runs} Run `mix gatehouse.openspec.task_commit compose-the-watch-tick-from-declared-passes --ticked` and `mix openspec.check`. Verify both green.
