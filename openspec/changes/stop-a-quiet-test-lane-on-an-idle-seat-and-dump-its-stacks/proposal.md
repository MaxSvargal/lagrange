## Why

A test lane on a check-host seat can print nothing for an hour while the seat's cores sit idle, and nothing ends it but the seat wall. Lane `rs08reach-1127` (`~/lanes/rs08reach-1127.md`, "178 runs"): gate4 ended at the seat wall of 3600 s with lane `test-r2-15of16` hung; gate7 (tip `f1a32ceb5b03`) ended the same way at the wall of seat 2, its lanes `test-r2-8of15` and `test-r2-13of15` having run with 26 idle cores and never ended. The run lost an hour each time and has no stack of the hung BEAM to say what it waited on, so the hang cannot be told from load or fixed.

`testing/FR-1397` (approved in `openspec/changes/bound-every-gate-wait/specs/testing/spec.md`) ends a child that printed nothing and used no CPU for `hang_minutes` (30 when unset). It does not reach this case: it is a bound on one child, not on a lane of a seat, it fires after 30 minutes and not by the seat's idle cores, and it ends the child without a stack. See design.md, Evidence.

## What Changes

- **A quiet lane on an idle seat is stopped (`testing/FR-1582`).** A test lane that has printed nothing for `lane_quiet_minutes` (10 when unset) while the seat's idle cores are at least half its cores is hung.
- **Its stacks are dumped first.** The seat asks the lane's BEAM for the stack of every process (a `:erlang.process_info(pid, :current_stacktrace)` listing of the processes that are neither waiting in `receive` on a timer nor idle) and writes it to the lane's log, then ends the lane's process group (TERM, then KILL 10 s on).
- **It is a named fault.** The lane's report ends with `hung: lane NAME printed nothing for N minutes with K idle cores` and the verdict names the fault `lane_hung`, so a rerun of only that lane is possible and the seat wall is never reached.

## Non-Goals

- The no-CPU bound of `testing/FR-1397` and the remote stream bound of `testing/FR-1398`: unchanged.
- Finding why a lane hangs: the dump is the evidence for a later change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1582` (added); it extends `testing/FR-1397`.

## Metric

- Gate runs ended by the seat wall with a lane that printed nothing: 2 of 2 runs of lane rs08reach-1127 on 2026-11-27 that ran lanes of the `test-r2` split. Target 0, each such lane ending at `lane_quiet_minutes` with a stack dump.

## Impact

- The seat-side lane runner of `lagrange-lane-gate` and its report writer (`packages/gatehouse/lib/gatehouse/heavy_run/`), and the `gates` settings schema row for `lane_quiet_minutes`.
