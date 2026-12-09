## 1. A dead run frees its slot (target: no slot held past one tick by a loop whose unit is gone)

- [x] 1.1 Test first: `coding-loop/FR-1992/S1` in `packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs`, from a slot holder whose unit is not active to a free slot line in one tick. It passes on the base (design D4) and pins the path. Verify: `mix test packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs` green.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/watch.ex` -- `orphans/3` drops `LoopMove.finish(loop, :failed)`; S1 finds the loop live and the slot held.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs` -- "coding-loop/FR-1992/S1 ends, keeps its work under its ref and frees its slot in one tick"

## 2. The silence bound (target: 0 slot hours past `silent_stop_after`)

- [x] 2.1 Test first: `coding-loop/FR-1993/S1` to `S3` in `packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs`. S1 is red on the base, which excuses a silent run while any `load:` hold stands. Then add `silent_stop_after:` and `Config.silent_stop_after/1` to `packages/lagrange_loop/lib/lagrange/loop/config.ex` and the silence clause of `unit_end/3` to `packages/lagrange_loop/lib/lagrange/loop/watch.ex` (design D2). Verify: `mix test packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs packages/lagrange_loop/test/lagrange/loop/watch_keeps_work_running_test.exs` green, except the base finding that reads `/proc` on macOS.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/watch.ex` -- `silenced?/4` answers false; S1 finds the unit not stopped.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs` -- "coding-loop/FR-1993/S1 ends past the silence bound while the load hold stands"

## 3. The alert (target: every run the watch ends is in the orchestrator's brief)

- [x] 3.1 Test first: `coding-loop/FR-2046/S1` in `packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs`, red on the base, which opens no item. Then open the `run_ended` item from `orphans/3` and `ended_units/4` in `packages/lagrange_loop/lib/lagrange/loop/watch.ex` (design D3). Verify: `mix test packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs` green.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/watch.ex` -- `orphans/3` does not call `run_ended/4`; S1 finds no item.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs` -- "coding-loop/FR-2046/S1 each end opens one orchestrator item naming the run and the reason"

## 4. A broken slot (target: 0 watch restarts caused by a slot)

- [x] 4.1 Test first: `coding-loop/FR-2047/S1` in `packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs`, red on the base, whose `Gc.return_slot/3` raises in a slot with no `.git` and ends the tick. Then set such a slot aside, and any slot whose return raises, in `packages/lagrange_loop/lib/lagrange/loop/gc.ex` (design D5). Verify: `mix test packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs` green.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/gc.ex` -- `Gc.apply/3` calls `returned/3` directly, past the `.git` check and the rescue; S1 raises `not a git repository`, the crash of the evidence.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs` -- "coding-loop/FR-2047/S1 is set aside with its files and freed, and the other slots return"

## 5. Gates

- [x] 5.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate end-a-dead-or-silent-loop-run-and-free-its-slot --strict` and the lane gate. Verify that each exits 0. {no-behavior: gate runs}
  Verify: `mix gatehouse.openspec.ids` exit 0 (id collisions: 0); `mix gatehouse.openspec.check` exit 0 (openspec: clean, advisories outside this change); `openspec validate end-a-dead-or-silent-loop-run-and-free-its-slot --strict` exit 0; `mix precommit` runs on the commit's tree through `task_commit`.
