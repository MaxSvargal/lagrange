## Why

While a gate's suites run, three samplers in the same gate VM each read the
host's whole process table on their own clock:

- `Gatehouse.StepCpu` reads every `/proc/<pid>/stat` every 500 ms
  (`packages/gatehouse/lib/gatehouse/step_cpu.ex:15`,
  `packages/gatehouse/lib/gatehouse/step_cpu.ex:178`,
  `packages/gatehouse/lib/gatehouse/step_cpu.ex:276`), through the whole
  gate;
- the `Gatehouse.Gates.Yield` sweeper runs `ps -A` every second while the
  lane pool is busy
  (`packages/gatehouse/lib/gatehouse/gates/yield.ex:23`,
  `packages/gatehouse/lib/gatehouse/gates/yield.ex:157-158`);
- each test lane's `Gatehouse.Tests.Watch` runs its own `ps -A` every
  second (`packages/gatehouse/lib/gatehouse/tests/watch.ex:11`,
  `packages/gatehouse/lib/gatehouse/tests/watch.ex:82`,
  `packages/gatehouse/lib/gatehouse/tests/watch.ex:116-117`), one per lane
  (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:632`).

So a gate with four lanes reads the table about seven times a second, and
every read walks all of the host's 860 processes. One read costs about 55 ms
of CPU, mostly in the kernel, on a host that already runs at load 45 to 55
on 16 cores. All three need the same thing: each process's parent, CPU
time, and for two of them RSS or niceness, which `/proc/<pid>/stat` holds.
The figures are in design.md, Evidence.

## What Changes

- **`testing/FR-1538`: one process-table read a second per gate VM.** A
  sampler in the gate VM reads `/proc/<pid>/stat` for every process at most
  once a second while any of its subscribers is live, and hands the same
  reading, with parent, CPU milliseconds, RSS and niceness, to
  `StepCpu`, the `Yield` sweeper and every lane's `Watch`. A lane over its
  RSS cap is still killed within about one second of a reading that shows it
  (`testing/FR-904`), and step CPU seconds stay as `testing/FR-1388`
  counts them.

Already covered, cited and not specified again:

| Concern | Covered by |
|---|---|
| A lane is killed past its RSS cap | `testing/FR-904` |
| A step's CPU seconds | `testing/FR-1388` |
| Other steps yield the CPU to the lanes | `testing/FR-1313` |
| A lane's CPU at its last samples | `testing/FR-1242` |

## Non-Goals

- Reading only a process's own descendants. The host's kernel has no
  `/proc/<pid>/task/<tid>/children` (MEASURED, design.md), so finding a
  tree's members needs the whole table.
- The other per-pid `ps` calls (`ps -p PID`); they read one process.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: FR-1538 is added.

## Impact

- `packages/gatehouse/lib/gatehouse/step_cpu.ex` (its table becomes the
  shared reading), `packages/gatehouse/lib/gatehouse/gates/yield.ex`,
  `packages/gatehouse/lib/gatehouse/tests/watch.ex`.
- No resource or migration changes.

## Metric

- Full process-table reads per second in a gate VM with four lanes:
  baseline about 7, target 1.
- CPU of those reads per gate-hour: baseline about 0.39 core, target about
  0.06 core (ESTIMATED from the per-read cost).
