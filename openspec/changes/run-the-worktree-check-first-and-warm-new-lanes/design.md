## Context

`Warm.check/1` (design D1 of the warm change) is a read of links and `priv/` directories: 80 to 112 ms on this repository's tree. The cheap stage of a prepush (`Gatehouse.Gates.Cheap`) names steps that recorded `gate_step` events measure under `GATEHOUSE_CHEAP_STEP_SECONDS`, so a step with no history is not yet in it.

## Decisions

### D1. The step

`ops/lib/gates.ex` adds `worktree_check`, class `:reads`, first in `list(:prepush)`, running `Gatehouse.OpenSpec.Warm.check(@root)`. It prints each finding as the check does and fails when there is one. No other step is made to wait for it; the cheap-stage rule runs it before a seat when its prerequisites allow (`testing/FR-1318`), and it has none.

### D2. The budget

A step exceeding 1 second is a finding of the step itself: the step records its own duration and fails when over, so a tree of thousands of links cannot hide a slow check in the cheap stage. 1 second is about 10 times the MEASURED 112 ms.

### D3. Lane creation

`LaneNew.create/3` replaces `clone_in/2` with `Warm.warm(dir, from: root)`. `clone_in/2` stays as `Warm.warm/2`'s copy step. A failure of the warm command is a note on stderr and the lane is still created, as `node_modules/3` already behaves, because a lane without a warm build still works.

## Risks

- The first prepush after this change has no `gate_step` history for the step, so it is outside the measured cheap stage until it has run. It is first in the list either way.
