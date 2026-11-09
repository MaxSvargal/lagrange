## Why

On 2026-11-10, with several lanes running at once on the owner's Mac
(each running `mix test`, `mix precommit` or `mix lagrange.land`), one
BEAM VM grew to 41 GB of RAM and the owner killed it by hand; which one
is unknown. Only in-VM gate steps are capped today: `Gatehouse.Capped`
runs a rule or a step under a heap cap (`verification/FR-904`).
`Gatehouse.Tests.Watch` caps a lane's RSS only when `mix gatehouse.lanes`
starts it (`testing/FR-904`), and `Gatehouse.Budget` keeps a memory
reserve for scheduling but stops nothing. A `mix test` started by a
lane agent, the loop or a person, its ETS tables and binaries, and a
test process outside `Capped` have no bound.

## What Changes

- `Gatehouse.Ceiling`: one watchdog process per VM samples
  `:erlang.memory(:total)` every 500 ms. Past the ceiling it prints the
  ceiling, the total, the command and directory, the memory by kind and
  the five largest processes with the current test's label, then halts
  with status 137.
- The ceiling is `GATEHOUSE_VM_CEILING` (MB), else the smaller of 8 GB
  and a quarter of the machine's RAM (`Gatehouse.Budget.total/0`).
- `Gatehouse.Tests.Recorder.attach/0`, which every package's and `ops`'
  test helper calls directly or through `LagrangeTestKit.start/1`,
  starts it and sets the default `max_heap_size` with kill to the step
  cap of `Gatehouse.Capped.cap(:step)` (`GATEHOUSE_HEAP_CAP`, else 4 GB).
- `mix gatehouse.run` (`mix precommit`, `mix prepush`) starts it without
  the heap default; `Gatehouse.Capped` already caps its steps.

## Non-Goals

- Memory of OS processes a VM spawns (Postgres, Chrome, child VMs). A
  child VM that boots through the same helper has its own watchdog;
  `Gatehouse.Tests.Watch` keeps the lane's process tree.
- Scheduling. `Gatehouse.Budget` still decides how many VMs run at once.
- Raising any timeout or changing any assertion.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1179`.

## Impact

- `gatehouse`: `Gatehouse.Ceiling` (new), `Gatehouse.Tests.Recorder.attach/0`,
  `Mix.Tasks.Gatehouse.Run`, and `Gatehouse.Budget.total/0` made public.
- Every package suite and `ops`: reached through their existing
  `Gatehouse.Tests.Recorder.attach/0` call; no helper changes.

## Consumers

- `packages/lagrange_engine/test/test_helper.exs`, and every other
  package's and `ops`' test helper: each calls
  `Gatehouse.Tests.Recorder.attach/0`, so each test VM gets the
  ceiling and the heap cap; the engine suite peaks at 868 MB.
  Cost: one process sampling every 500 ms per VM and one `sysctl` at
  start.
  Escape hatch: `GATEHOUSE_VM_CEILING` and `GATEHOUSE_HEAP_CAP` raise
  either bound for a run.
- `mix precommit` and `mix prepush`, through `mix gatehouse.run`: the
  gate runner VM gets the ceiling without the heap cap.
  Cost: the same sampling process.
  Escape hatch: `GATEHOUSE_VM_CEILING`.
- Axonn, Reelsberry, RESHER: their suites start through
  `LagrangeTestKit.start_platform/1`, which calls
  `Gatehouse.Tests.Recorder.attach/0`, so each test VM gets the
  ceiling and the heap cap through their pin.
  Cost: one process sampling every 500 ms per VM and one `sysctl` at
  start.
  Escape hatch: `GATEHOUSE_VM_CEILING` and `GATEHOUSE_HEAP_CAP` raise
  either bound for a run.
