## 1. The id to act on

- [x] 1.1 Write `coding-loop/FR-2063/S1` first in `packages/lagrange_loop/test/lagrange/loop/inbox_line_test.exs` with `Lagrange.Loop.Test.LoopCase`, red on the base, whose line has no id. Then lead each inbox line with the id of design D1 in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`. Fault-injection plan: print the loop id as the first field; `answer` finds no run and S1 fails. Oracle: printing the item id for an ask fails the `answer` step. {tokens: 15000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/inbox_line_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex -- an ask entry led by its loop id instead of its run id (`answer` still resolves a loop prefix, so the label check is what catches it)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/inbox_line_test.exs:33 -- "an ask line's first field answers the run"

## 2. Whole blocker lines

- [x] 2.1 Find where the watch's blocker line is cut on a loop host (journal line limit or logger `max_size`) and write the limit and its source under this task. Then write `coding-loop/FR-2064/S1` in `packages/lagrange_loop/test/lagrange/loop/watch_blocker_line_test.exs`, red on the base, and add the split of design D2 to `Lagrange.Loop.Watch`. Fault-injection plan: split at the byte limit inside a name; a blocker name is cut and S1 fails. Oracle: dropping the lines after the first fails S1's count. {tokens: 20000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/watch_blocker_line_test.exs` green.
  Limit: no line limit in the watch, its Mix shell or the loop_host journald drop-in (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/journald-90-loop-host.conf.j2` sets only `SystemMaxUse`; journald's own `LineMax` default is 48K); the lane may not reach a loop host, so the cut stays the one the orchestrator measured on 2026-12-06, near 1 KB. `Lagrange.Loop.Watch.line_limit/0` is 1000 bytes, under that cut.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `blocker_lines/2` returning only the last line, dropping the lines before it
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_blocker_line_test.exs:31 -- "forty blockers all reach the journal"

## 3. Resume with a reason

- [x] 3.1 Write `coding-loop/FR-2065/S1` first in `packages/lagrange_loop/test/lagrange/loop/resume_reason_test.exs`, red on the base, which rejects `--reason`. Then add `--reason` to every `resume` form and the lift payload of design D3. Fault-injection plan: record the reason on the hold instead of its lift; `status` shows it on the hold and S1 fails. Oracle: accepting the flag without recording it fails S1. {tokens: 15000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/resume_reason_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex -- `lifted/3` dropping `opts[:reason]` (the flag accepted, nothing recorded on the lift)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/resume_reason_test.exs:33 -- "a change resumed with a reason shows it"

## 4. Gates

- [x] 4.1 Run `mix openspec.check` and `openspec validate name-the-run-and-the-reason-in-the-loop-commands --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 6000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
