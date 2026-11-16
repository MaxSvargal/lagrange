## 1. The product's archive steps

- [x] 1.1 Write `coding-loop/FR-270/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/finish_archive_steps_test.exs` over the fixture repository of `finish_test.exs`; red while `loop:` rejects `archive:`. Then add `archive: []` to `Lagrange.Loop.Config` with D3's validation, and the steps argument to `Lagrange.Loop.Finish.archive/3` with D3's undo and finding; pass `st.config[:archive]` from `Runner.archive/3`. Verify S1, S2 and `finish_test.exs`. Oracle: S1's file names the archived directory only when the steps run after `openspec archive`; steps run after the commit leave an archive commit in S2 and fail it.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/finish.ex -- the archive commit was made before the archive steps ran in `archive/3`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_archive_steps_test.exs:46 -- "coding-loop/FR-270/S2 a failing archive step undoes the archive and goes to a repair"
- [x] 1.2 Write `coding-loop/FR-270/S3` first in the same file, with a check that fails on the archived change's contract test until its path is fixed; red while the repair prompt omits the move. Then add D4's line to `Finish.repair_task/4` for `:archive` and `:gate`. Verify S3. Oracle: the prompt holds `openspec/changes/archive/` and the gate's finding; a line added for every kind shows in `finish_test.exs`'s review repair and fails its prompt assertion.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/finish.ex -- the moved line was added to the repair task of every kind, not only `:archive` and `:gate`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_archive_steps_test.exs:72 -- "coding-loop/FR-270/S3 a contract test broken by the move reaches the coder with the move named"

## 2. The finish of a change that arrives finished

- [x] 2.1 Write `coding-loop/FR-269/S1`, `S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/finish_arrived_test.exs` with the scripted agent and a fixture change whose tasks are all ticked on the base; S1 red while the loop converges with nothing archived. Then add D1's `arrived/3` to `Lagrange.Loop.Runner.finish/3`. Verify S1 to S3, `finish_test.exs` and `skip_test.exs`. Oracle: S1's scripted agent records no session; a branch that also takes changes with only attended tasks open archives the fixture of `skip_test.exs` and fails it, and one that skips `ArchiveReady` archives S2's change.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `arrived/2` skipped `Gatehouse.OpenSpec.ArchiveReady.reasons/2` and archived at once
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_arrived_test.exs:51 -- "coding-loop/FR-269/S2 a reason against the archive parks the change with it"

## 3. The watch

- [x] 3.1 Write `coding-loop/FR-269/S4` and `S5` first in `packages/lagrange_loop/test/lagrange/loop/watch_finished_test.exs` over `Watch.decide/2` with built rows and contexts; S4 red while `ran` drops the change. Then add `finished:` to `Watch.read/2`, `tried` and `person_items` to the tick's context, D2's rule to `decide/2`, and the critical item to `tick/2` beside `exhausted/3`. Verify S4, S5, `watch_test.exs`, `line_test.exs` and `watch_unit_test.exs`. Oracle: S4 at the commit of an earlier start must wait; a rule that ignores `tried` starts it and fails S4, and one that ignores the radius starts S5's change.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `finished_wait/2` ignored `ctx[:tried]`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_finished_test.exs:51 -- "coding-loop/FR-269/S4 the watch starts a finished change again on a new base commit"

## 4. Gates

- [x] 4.1 Run `mix gatehouse.openspec.id_next coding-loop --peek` and confirm `coding-loop/FR-269` and `FR-270` are still this change's. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate archive-a-finished-change-from-the-loop --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
