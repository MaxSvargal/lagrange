## 1. The id to act on

- [ ] 1.1 Write `coding-loop/FR-2063/S1` first in `packages/lagrange_loop/test/lagrange/loop/inbox_line_test.exs` with `Lagrange.Loop.Test.LoopCase`, red on the base, whose line has no id. Then lead each inbox line with the id of design D1 in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`. Fault-injection plan: print the loop id as the first field; `answer` finds no run and S1 fails. Oracle: printing the item id for an ask fails the `answer` step. {tokens: 15000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/inbox_line_test.exs` green.

## 2. Whole blocker lines

- [ ] 2.1 Find where the watch's blocker line is cut on a loop host (journal line limit or logger `max_size`) and write the limit and its source under this task. Then write `coding-loop/FR-2064/S1` in `packages/lagrange_loop/test/lagrange/loop/watch_blocker_line_test.exs`, red on the base, and add the split of design D2 to `Lagrange.Loop.Watch`. Fault-injection plan: split at the byte limit inside a name; a blocker name is cut and S1 fails. Oracle: dropping the lines after the first fails S1's count. {tokens: 20000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/watch_blocker_line_test.exs` green.

## 3. Resume with a reason

- [ ] 3.1 Write `coding-loop/FR-2065/S1` first in `packages/lagrange_loop/test/lagrange/loop/resume_reason_test.exs`, red on the base, which rejects `--reason`. Then add `--reason` to every `resume` form and the lift payload of design D3. Fault-injection plan: record the reason on the hold instead of its lift; `status` shows it on the hold and S1 fails. Oracle: accepting the flag without recording it fails S1. {tokens: 15000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/resume_reason_test.exs` green.

## 4. Gates

- [ ] 4.1 Run `mix openspec.check` and `openspec validate name-the-run-and-the-reason-in-the-loop-commands --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 6000}
