## 1. On lane/lgloopsched-1204

- [ ] 1.1 `coding-loop/FR-2012/S1`: the start rule skips a change a `waiting` loop holds a key on (`Store.LoopMove.leased/1`, the `:leased` context of `Watch.decide/2`). {tier: standard}
  Verify: `mix test test/lagrange/loop/watch_schedule_test.exs test/lagrange/loop/live_loop_test.exs` - the parked-change test failed on the base (`decision.start` was `[["c"]]`) and passes; `coding-loop/FR-293/S3` keeps its one `start_refused` for a running holder.
  Fault-injection: `leased/1` returned `%{}`; it kept running holders too.
  Caught-by: `watch_schedule_test.exs` "a change a parked loop holds waits on that loop" (`assert decision.start == []`); running holders - `coding-loop/FR-293/S3` (`assert [refused] = events(..., "start_refused")`).
- [ ] 1.2 `coding-loop/FR-2012/S2`: `Watch.summary/2` prints only changed waits against the previous tick; `mix lagrange.loop watch` passes it the previous waits.
  Verify: the journal test failed on the base (no `summary/2`) and passes.
  Fault-injection: every waiting change printed (`before == nil or true`).
  Caught-by: "the journal names a waiting change only when its reason changes" (`refute text =~ "\n  a: x"`).
- [ ] 1.3 `coding-loop/FR-2013/S1`: `decide/2` fits lines, not changes, to the free slots (`fit_slots/3`).
  Verify: the line test failed on the base (`[["a"]]`) and passes; `coding-loop/FR-588/S1`, `S2` pass.
  Fault-injection: `Enum.split(lines, slots.free)` over the flattened changes.
  Caught-by: "a line of several changes takes one free slot" (`assert decision.start == [["a", "b"]]`).
- [ ] 1.4 `coding-loop/FR-2014/S1`, `S2`: `ran/3` decides on the newest resumable loops when they hold a platform crash; `Crashes.class/3` reads a loop-database error as `platform`.
  Verify: the restart test failed on the base with "the watch does not start it again until mix lagrange.loop resume" and passes; `coding-loop/FR-015/S5` and `coding-loop/FR-325/S1`, `S2` pass.
  Fault-injection: `streak == ls` required again; the `Postgrex` pattern dropped from `host?/1`.
  Caught-by: "a platform crash after a failure on merits starts again after its backoff" (`assert reason =~ "ended in a platform crash"`); "an error of the loop database is a platform crash".

## 2. Open

- [ ] 2.1 Write `coding-loop/FR-2013/S2` over a pool whose slot 2 directory was removed; make `Slot.take/2` and `Slot.switch/4` pass it.
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/slot_rebuild_test.exs` green, placing `coding-loop/FR-2013/S2`.
- [ ] 2.2 Retry a failed change once on a base commit that changed a file or step its failure names (`coding-loop/FR-2014`), with its scenario first.
- [ ] 2.3 Take no exclusive lock for append-only paths and narrow a package path lock to the files the open tasks name (`coding-loop/FR-2015/S1`, `S2`), scenarios first; `Lagrange.Loop.Locks`.
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/locks_test.exs` green, placing `coding-loop/FR-2015/S1` and `coding-loop/FR-2015/S2`.
- [ ] 2.4 Lapse the watch's claim kept at a stop after `claim_lapse_hours` (`coding-loop/FR-2016/S1`), scenario first; `Watch.claimed/3`.
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/watch_claim_lapse_test.exs` green, placing `coding-loop/FR-2016/S1`.
- [ ] 2.5 After the deploy, read the proposal's Metric on 130 for 7 days and add a `MEASURED` row to `docs/agents/measurements.md`. {no-behavior: a measurement} {tier: standard}

## 3. On lane/lgtick-1224

- [x] 3.1 Run the heavy passes and the read of the base beside the tick, each in a lane of `Watch.Beside`, so none holds the start step; claims, holds, locks and the limit of turns stay read at the start (`coding-loop/FR-10324`, `scr/001`). {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/watch_beside_test.exs test/lagrange/loop/watch_tick_steps_test.exs` green.
  Fault-injection: the warm pass run in the tick; `hold_moved/2` holding nothing; an unknown landed answer read as landed; a lane's fault left out of the report; the landed answers not written; a kept answer asked again after each move of main.
  Caught-by: `watch_beside_test.exs`, one test each: "a startable change starts within the limit while every heavy pass takes ten minutes"; "a hung read of the base leaves the starts on the last view, a moved change waits"; "a branch with no known answer holds its change until the claims pass read it"; "a pass past its deadline is one critical item, the starts go on, and it runs again"; "an answer on a hand-back outlives the BEAM that asked"; "an idle tick and one after main moved spawn no git per branch".
- [ ] 3.2 After the pin raise, read `tick=` in the journal of both loops: under 60 000 ms at the median of 10 ticks, and a startable change started within two ticks. {no-behavior: a measurement} {tier: standard}
