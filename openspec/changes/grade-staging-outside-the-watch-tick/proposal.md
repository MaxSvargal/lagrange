## Why

The watch grades a staging candidate inside its own tick. `Lagrange.Loop.Watch.tick` calls `Lagrange.Loop.Staging.tick/4` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:255`), which, for a head the verdict record does not hold, prepares a scratch worktree and runs the whole `prepush` through `Gate.check` before it returns (`packages/lagrange_loop/lib/lagrange/loop/staging.ex:296`, `graded/3` at line 337). Until that prepush ends the watch starts no run, answers no item and logs nothing, so the loop looks silent and its base looks stale.

## Evidence

- 2026-11-21, dev1: the RESHER watch blocked in the scope unit `lagrange-gate-d0d3c78cd901-1795260817` (`mix gatehouse.run prepush --base main --json`) from 14:33 MSK; at 16:47 MSK the unit was still running, 1 h 28 min of CPU on 2 schedulers, and the watch had started no run in those 2 h 14 min.
- The staging prepush runs on the loop host in the watch's own run slice, not through the check host the loop's other gates use, so a busy loop host stretches it further (load 26 to 31 on dev1 in the same window).
- The change that ran the grade in a scope unit (`deployment/FR-349`) bounded its memory, not its wait: the tick still waits for the unit.

## What Changes

- **The tick starts the grade and goes on.** A staging candidate with no verdict starts its prepush as a unit of its own and the tick returns `{:waiting, "prepush runs on SHORTSHA"}`; a later tick reads the recorded verdict and deploys or reports the red. The watch runs, answers and logs while the grade runs.
- **One grade per candidate.** A tick that finds the candidate's unit still running starts no second one; a newer stable head cancels the older candidate's grade.
- **The grade runs where the other gates run.** With a `verify_host` in the host profile the staging prepush runs there, as the run's gates do.
- The scenario that expects the staging verdict recorded by the same tick changes to expect it on the tick after the unit ends.

## Non-Goals

- Changing when a head is stable or what staging deploys.
- Routing gates to the check host in general; the host lane owns that.

## Impact

`packages/lagrange_loop` (`Staging.tick/4`, `Watch.tick`), the staging scenarios of the loop watch.

## Consumers

- The RESHER loop on dev1, whose watch stood 2 h 14 min in one staging prepush on 2026-11-21: it keeps starting runs while staging grades a head (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:255`).
  Cost: one more tick between a green prepush and the deploy.
  Escape hatch: `mix lagrange.loop pause --staging`, as now.
- The Lagrange loop on dev1, which deploys its own staging through the same tick (`packages/lagrange_loop/lib/lagrange/loop/staging.ex:69`): its answers and runs stop waiting on that grade.
  Cost: the same extra tick.
  Escape hatch: the same pause.
