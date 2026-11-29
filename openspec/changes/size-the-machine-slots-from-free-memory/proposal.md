## Why

The owner asked on 2026-11-28 (translated): "Why is memory the bound? By the
calculations it should fit. Any optimization ideas?", and that the CI server
be fully loaded. The memory bound of `testing/FR-901` is kept inside one run
and lost across runs:

- `Gatehouse.Budget` says free memory sizes its memory bound and that bound
  "never is" oversubscribed (`packages/gatehouse/lib/gatehouse/budget.ex:7`).
  Its mem-bound sizes only the `lanes N` of one step
  (`packages/gatehouse/lib/gatehouse/budget.ex:78`).
- The machine's slots, which every run on the host shares, were
  `GATEHOUSE_MACHINE_SLOTS`, else `System.schedulers_online/0`, with no
  memory term (`Gatehouse.HeavyRun.machine_slots/0`, line 315 of
  `packages/gatehouse/lib/gatehouse/heavy_run.ex` at d76b8f0e9). The lane
  pool's cap (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1409`) and the
  queue's pack (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:2176`) use
  that count.
- On 178 (64 cores, 62 GB) one RESHER whole-suite run packed 67 items onto 64
  lanes and held 43 VMs, 30.6 GB, beside other runs. 64 slots of 0.8 GB are
  51 GB against the 43.7 GB `memory.high` of `lagrange-runs.slice`: swap 6 of
  7 GB, memory PSI full avg60 8% (design.md, Evidence).

## What Changes

- **`testing/FR-1602`: the machine's slots fit its free memory.** The count
  is the smaller of the schedulers and the free memory of the run's control
  group chain (`Gatehouse.Budget.available/0`) less the reserve over the
  `unit:lane` cost, one at least, sized once a run; `GATEHOUSE_MACHINE_SLOTS`
  still pins it and turns the memory wait off. The turn ports keep their
  place past the schedulers' span.
- A slot taker that reads free memory under the reserve waits while another
  slot is held.
- The queue's plan line names its bound: `on 18 lanes (mem-bound: ...)`,
  `(cpu-bound: 64 schedulers)`, `(pinned by GATEHOUSE_MACHINE_SLOTS)`.

## Non-Goals

- The lane gate's own admission by pressure and free memory
  (`admit-a-gate-run-by-cpu-pressure-and-free-memory`, `deployment/FR-1586`):
  it admits whole runs at the host entry; this sizes the test VMs inside them.
- The `unit:lane` row of `ops/baselines/memory.tsv`: the file is a banded
  ratchet owned by a person. Until it carries a row, a lane costs the 2 GB
  fallback (design.md, D4).
- Removing the 178 pin of 44 slots in the `check-host-178` role.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1602`, beside `testing/FR-901`.

## Consumers

- Lagrange: `packages/gatehouse/lib/gatehouse/heavy_run.ex` sizes the slots every lane of every Lagrange gate run takes on a host.
- RESHER: its whole-suite runs take the same slots through its gatehouse pin, so a RESHER and a Lagrange run on 178 share one memory-sized count.

Cost: one memory reading per run and one per slot taken while memory is short; a host whose lanes cost less than the fallback runs fewer VMs until its `unit:lane` row is written.
Escape hatch: `GATEHOUSE_MACHINE_SLOTS` pins the count as before.

## Impact

- Apps: `gatehouse` (`Gatehouse.HeavyRun`, `Gatehouse.Tests.Lanes`).
- A host with no pin and no `unit:lane` row runs at most (free - reserve) / 2 GB
  test VMs at once: 18 on 178 at 43.7 GB free.
