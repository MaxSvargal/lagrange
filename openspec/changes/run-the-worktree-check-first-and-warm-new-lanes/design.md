## Context

`Warm.check/1` (design D1 of the warm change) is a read of links and `priv/` directories: 80 to 112 ms on this repository's tree. The cheap stage of a prepush (`Gatehouse.Gates.Cheap`) names steps that recorded `gate_step` events measure under `GATEHOUSE_CHEAP_STEP_SECONDS`, so a step with no history is not yet in it.

## Decisions

### D1. The step

`ops/lib/gates.ex` adds `worktree_check`, class `:reads`, first in `list(:prepush)`, running `Gatehouse.OpenSpec.Warm.check(@root)`. It prints each finding as the check does and fails when there is one. No other step is made to wait for it; the cheap-stage rule runs it before a seat when its prerequisites allow (`testing/FR-1318`), and it has none.

### D2. The budget

A step exceeding 1 second is a finding of the step itself: the step records its own duration and fails when over, so a tree of thousands of links cannot hide a slow check in the cheap stage. 1 second is about 10 times the MEASURED 112 ms.

By SCR-001 the second is CPU time, not wall time: `Ops.Gates.WorktreeCheck` runs the check in a child `elixir` with only `gatehouse_openspec`'s code on its path, reads `:erlang.statistics(:runtime)` (user and system time of every thread) around `Warm.check/1` there, and fails when it is over 1 second. The child keeps the read-only steps that run beside this one in the gate's VM out of the count. The red names the CPU time, the budget and the wall time; the wall time is not judged. MEASURED 2026-11-17: 28 ms of CPU for 235 to 253 ms wall at load 45 to 77, where the wall-clock budget failed at 1222 to 5389 ms at load 70 to 96. The guard that does not depend on the host is the listing count of `warm_worktree_test.exs`.

### D3. Lane creation

`LaneNew.create/3` replaces `clone_in/2` with `Warm.warm(dir, from: root)`. `clone_in/2` stays as `Warm.warm/2`'s copy step. A failure of the warm command is a note on stderr and the lane is still created, as `node_modules/3` already behaves, because a lane without a warm build still works.

## Risks

- The first prepush after this change has no `gate_step` history for the step, so it is outside the measured cheap stage until it has run. It is first in the list either way.
