## 1. Session hook

- [x] 1.1 Write `testing/FR-1003/S5`, `S6` and `S7` first in `packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs`, reading the `mix` stub's log, which also records `MIX_ENV`. S5 and S7 are red on `main`, where every step runs with no env. Then add the stamp and the test env to `session-start.sh`. Verify S1, S2, S5, S6 and S7. Oracle: a stamp written before the steps pass makes S2's next session skip `deps.get`, so S2 opens a second session after the failure and expects `deps.get` in the log again.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh -- wrote the stamp before the steps ran
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs -- "testing/FR-1003/S2 a failed deps.get starts the session and names it"
- [x] 1.2 Write `testing/FR-1003/S4` with a stub `mix compile` that sleeps past a wait shortened by `GATEHOUSE_PREPARE_WAIT` for the test, red on `main`. Then add the background subshell, the log and the named step. Verify S4. Oracle: a hook that kills the background step when it stops waiting passes the context check and leaves no stamp, so S4 waits for the stamp.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh -- killed the background step and its children (`pkill -P "$pid"; kill "$pid"`) when the wait ended
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs -- "testing/FR-1003/S4 a slow preparation ends the hook within the wait and finishes behind it"

## 2. Lane worktrees

- [x] 2.1 Write `ops/test/seed_builds_test.exs` cases for `testing/FR-1045/S2` and `S3` first, with fixture checkouts whose `deps/` differ from the lock and a stubbed `mix deps.get`. Red on `main`, where `prepare/2` touches no `deps/`. Then add the deps step to `Ops.Lanes.prepare/2`. Verify S2 and S3. Oracle: cloning every dependency from the main checkout, even present ones, passes S3 but overwrites a dependency the worktree fetched for a newer lock, so S2 gives the worktree a newer `deps/oban` than the main checkout's.
  Fault-injection: ops/lib/lanes.ex -- clone_missing_deps/2 removed and re-cloned every dependency of the main checkout, present ones included
  Caught-by: ops/test/seed_builds_test.exs -- "a worktree's deps reach its lock: the missing ones cloned, the stale ones fetched, its own kept"
- [x] 2.2 Write `testing/FR-1045/S1` as a test that runs a real `mix deps.get` offline against a fixture lock naming `elixir_make` and a cloned `deps/`; verify it. Then, in a fresh lane worktree, run the `lagrange_hosting` lane and record the result here. Oracle: a run that reuses the main checkout's `_build` hides a missing dependency, so the lane runs with its own `_build`.
  {no-behavior: a test of 2.1's preparation against a real `mix deps.get` and a recorded lane run; no new logic}
  Note (2026-11-05): `ops/test/seed_builds_test.exs` "a real offline deps.get brings a fresh worktree's deps to a lock naming elixir_make" passes with `HEX_OFFLINE=1`. Lane run: a fresh detached worktree of this branch at 2ccdef38 with no `deps/` and an empty `_build`; `Ops.Lanes.prepare_deps/3` with `HEX_OFFLINE=1` cloned 132 dependencies from the main checkout and stamped the lock in 25 s; `Gatehouse.Tests.Lanes.run/3` on the `lagrange_hosting` lane with `Ops.Lanes` as its table compiled everything in that worktree, `muontrap` included (`CC muontrap.o`), and printed `lagrange_hosting: Result: 489 passed (11 properties, 478 tests), 7 excluded`, exit 0, 868 s in all. Neither log holds `the dependency is not available`.
- [x] 2.3 Run `packages/lagrange_hosting/test/lagrange/hosting/extension_test.exs` in the prepared worktree and fix what fails; it was edited without being run.
  {no-behavior: a recorded run; it passed, so nothing was fixed}
  Note (2026-11-05): in the fresh worktree of 2.2, `MIX_ENV=test mix test test/lagrange/hosting/extension_test.exs` in `packages/lagrange_hosting` printed `Result: 11 passed`; the whole lane run of 2.2 holds it too.
- [x] 2.4 Replace the hand-copy recipe for a lane worktree's `deps/` in `docs/agents/testing-runs.md` with the gates' preparation; keep the `_build` warning.
  {no-behavior: a docs paragraph; no logic}
  Note (2026-11-05): `docs/agents/testing-runs.md` held no `deps/` copy recipe on this branch or on `main` (`command grep -n deps` finds none); the paragraph that says lane `deps/` come from the gates' preparation is added above the kept `_build` warning.

## 3. Gates

- [x] 3.1 Run `mix precommit` and `openspec validate prepare-a-worktree-once-per-lock --strict`.
  {no-behavior: gate runs; no logic}
  Note (2026-11-05): after merging local `main` again (b76d18fb), `mix precommit` passes, and `openspec validate prepare-a-worktree-once-per-lock --strict` prints that the change is valid.

## 4. Hand-back builds

- [x] 4.1 Prepare the hand-back's trial worktree once per lock. `mix gatehouse.handback` (`testing/FR-1034`) clones the lane's `_build` into a new temporary checkout per run, and the whole umbrella recompiled there, `muontrap` included (`CC muontrap.o`): on 2026-11-06 one hand-back of `lane/lane-handback` filled the disk while compiling `lagrange_host`. Write a test first that a second hand-back on an unchanged lock compiles no dependency, red on `main`; then give the trial merge a worktree prepared by `Ops.Lanes.prepare/2` at a fixed path per lane, so its build manifests stay valid between runs. Verify it, and record one hand-back's wall time and added disk as `MEASURED`.
  Verify: `packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs` and `packages/gatehouse/test/gatehouse/handback_test.exs`, 17 passed. Both new tests were red on the base: the second run printed `==> dep` and `Compiling 1 file (.ex)`.
  Note (2026-11-13): `Gatehouse.Handback` with `Gatehouse.Handback.Slot` puts the trial worktree at `_build/gatehouse_handback/trial` of the lane when the lane's git ignores that path, and parks each ignored `_build/` of the trial tree in `_build/gatehouse_handback/builds` before it removes the worktree, so `testing/FR-1034`'s "no throwaway worktree remains" still holds. The tree's `Ops.Lanes.prepare/2` runs inside the trial's own gate as before; the fixed path is what keeps Mix's manifests valid (an experiment with a path dependency: restored at the same path, nothing compiles; cloned to a new path, the dependency and the project compile again). A lock file holding the OS pid lets one run take the slot; a second run of the same lane at once takes a throwaway path with a clone of the lane's `_build`, so two preparations never share one build.
  Fault-injection: packages/gatehouse/lib/gatehouse/handback/slot.ex -- the slot's lock opened without `:exclusive`, so two runs at once took one slot
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs -- "two hand-backs of one lane at once each pass and keep one build"
  Fault-injection: packages/gatehouse/lib/gatehouse/handback/slot.ex -- the slot never taken, every run at a new throwaway path as on the base
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs -- "a second hand-back on an unchanged lock compiles no dependency"
  Open (2026-11-13): `mix precommit` passes but for `loop.rehearsal`, which needs `openspec/changes/prepare-a-worktree-once-per-lock/rehearsal.txt` from `mix lagrange.loop rehearse` with a signed-in agent CLI on the loop host.
  MEASURED 2026-11-13 on the owner's macOS laptop (Darwin 25.5), two `mix gatehouse.handback` runs of `lane/worktree-once` at 65a1049 one after the other, with the loop host's split (`precommit --all` here), each red only on `loop.rehearsal`: the first, with no slot, 401 s at load 8 to 13, leaving a slot of 2,285,568 KiB by `du -sk` (copy-on-write clones count in full); the second, from the parked builds, 253 s at load 13 to 17, the slot growing by 5,524 KiB and the volume's used blocks by 34,856 KiB. `boundary.packages` took 344.0 s then 150.7 s and `gettext` 150.9 s then 37.7 s.

## 5. One command for a lane worktree

- [x] 5.1 Write `testing/FR-1109/S1`..`S3` first in `packages/gatehouse_openspec/test/lane_new_test.exs` (temp git repos, a `mix` stub on `PATH`), red on `main` where no command exists. Then add `Gatehouse.OpenSpec.LaneNew` and `mix gatehouse.lane.new`, which run `session-start.sh` on the new worktree in place of a second copy of the prepare steps. Verify S1..S3. Oracle: a command that creates the worktree but never clones `deps/` and `_build/` still passes a stub-only check of the log, so S1 reads the cloned marker files.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex -- cloned neither `deps/` nor `_build/`
  Caught-by: packages/gatehouse_openspec/test/lane_new_test.exs -- "a lane worktree is created, cloned from the checkout and prepared"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex -- dropped the existing-directory refusal
  Caught-by: packages/gatehouse_openspec/test/lane_new_test.exs -- "an existing branch or directory is refused and nothing is created"
- [x] 5.2 Point `docs/agents/testing-runs.md` at the command in place of any hand recipe.
  {no-behavior: a docs paragraph; no logic}
