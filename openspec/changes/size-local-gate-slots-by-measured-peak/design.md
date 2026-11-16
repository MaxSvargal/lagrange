## Context

See proposal.md, Why. `Gatehouse.GateSlot` (`packages/gatehouse/priv/mix/gate_slot.exs`)
is loaded by each project's `mix.exs` before its dependencies compile. Its
`count/3` returns `max(1, min(div(cores, 4), div(free, 6 GiB)))`, with
`free` read live from `vm_stat` (free, inactive, speculative and purgeable
pages) or `MemAvailable`. The slot holder is the `mix` process that runs
the gate in-process, and its child processes (test lanes, tools) are its
descendants. Slot records live under `$XDG_STATE_HOME/gatehouse`.

## Evidence

MEASURED 2026-11-16 on the developer Mac (14 cores, 36 GiB RAM, about
9.2 GiB free by the slot's own reading), lane worktree `gate-speed-2` at
`d90b69eac`, `GATEHOUSE_LOCAL_ONLY=1 /usr/bin/time -l mix precommit --all`,
the process tree's summed RSS sampled every 2 s:

| Run | Wall | Tree peak | Largest process (`time -l`) | Load at start |
|---|---|---|---|---|
| 1 (cold: deps compiled) | 547.2 s | 1.93 GiB | 1.38 GiB | 4.9 |
| 2 (warm) | 88.7 s | 1.49 GiB | 1.45 GiB | 27.1 |
| 3 (warm) | 95.2 s | 1.78 GiB | 1.54 GiB | 19.8 |
| Median | 95.2 s | 1.78 GiB | 1.45 GiB | |

The run used about 1.1 cores on average when cold ((374.7 + 219.3) s CPU
over 547.2 s) and 2.0 cores warm. With the 6 GiB guess the pool holds 1
slot; with 3 GiB it holds 3. The same evening this lane's own
`mix precommit` waited about 14 minutes (23:43 to about 23:57) with
"all 1 held" by another worktree's precommit, after dev1 refused the
offload at load 25.8. The `give-the-main-proof-priority` design
measured a whole local prepush tree at 2.0 GB, in line with these.

## Goals / Non-Goals

**Goals:** the slot reservation tracks what a gate uses on this machine;
the default stays safe until there is evidence.

**Non-Goals:** a per-step memory budget; changing the core bound; sizing
loop-host seats (`deployment` roles set those).

## Decisions

- **D1. Measure the tree, not the largest process.** `/usr/bin/time -l`
  reports only the largest process (1.45 GiB median) and misses lanes that
  run together; the tree sum (1.78 GiB) is what free memory must cover. A
  sampler process in the gate's VM sums the RSS of the gate's process and
  its descendants every 2 s from `ps -A -o pid=,ppid=,rss=`; on Linux,
  when the run has its own control group, its `memory.peak` is read
  instead. *Alternative:* `/usr/bin/time -l` around the alias. Rejected:
  it undercounts, as the table shows.
- **D2. Median of 5 times 1.5, 3 rows before it counts.** The median
  ignores one cold run with a compile; 1.5 covers a sample missed between
  two readings and a test that grows; 3 rows keep one odd run from
  setting the size. *Alternative:* the maximum of the last 5. Rejected:
  one cold compile would set the size for every warm run.
- **D3. Per gate.** Rows and the reservation are per gate name, since a
  prepush with suites is heavier than a precommit; a run reads its own
  gate's size when it counts the slots it may try.
- **D4. Where rows live.** One JSON-lines file `gate-peaks` beside the
  slot records, trimmed to the last 50 rows a gate when written, so every
  checkout on the machine shares one history.
- **D5. Enforcement.** `testing/FR-1311/S1` to `S4` call `count` with
  fixture rows, cores and free bytes; `testing/FR-1310/S1` runs a fixture
  gate that starts two sleeping children holding known memory.

## Reuse record

- `Gatehouse.GateSlot.count/3` and `free/0`: adopted; the reservation
  replaces the `@per_slot` constant.
- `Gatehouse.Budget` memory readers (`total/0`, cgroup room under
  `testing/FR-1242`): not adopted; `gate_slot.exs` runs before
  dependencies compile and cannot call package modules, as its moduledoc
  says.
- Lane `VmHWM` records of `bound-the-prepush-plan-and-stop-it-at-the-first-red`
  (`testing/FR-1305/S4`): not adopted; they are per test lane inside
  `affected`, not per gate run.
- `Gatehouse.GateSlot.Offload` (`testing/FR-1247`): complementary; fewer
  waits leave fewer runs to offload.

## Risks / Trade-offs

- [Two runs read free memory before either has grown] Free memory is read
  live when each run counts, and the light slots and the core bound still
  hold; a later run sees what earlier runs use.
- [A gate grows past its rows] The 1.5 factor and a rolling median of 5
  follow it within 5 runs; `GATEHOUSE_GATE_SLOT_GIB` pins a size.
- [Sampling misses a peak shorter than 2 s] The 1.5 factor covers it, and
  a Linux run with its own control group reads `memory.peak`, which
  misses nothing.

## Migration Plan

None: with no rows the size is 6 GiB, as today. Roll back by setting
`GATEHOUSE_GATE_SLOT_GIB=6`.
