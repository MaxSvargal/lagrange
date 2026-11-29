## Why

Both machines that run coding agents stay above the load ceiling the gates
use, so every seat, slot and offload stays closed for hours. The
gate-limits audit of 2026-11-20 (design.md, Evidence) found:

- **The loop host.** `slots:` in dev1's `loop_host.exs` went from 4 to 10 on
  2026-11-19, and the five-minute load has been 35-43 on 16 cores since,
  against the seat ceiling of 24 (16 CPUs times 1.5,
  `packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:17`). The loop's own
  turn admission (`coding-loop/FR-412`,
  `packages/lagrange_loop/lib/lagrange/loop/load_admission.ex:33-51`) holds
  a new turn only over `load_per_core` 2.0 times the cores
  (`packages/lagrange_loop/lib/lagrange/loop/config.ex:105`), 32 on dev1,
  on the one-minute figure: a bound a third above the ceiling every gate
  is admitted against, on a different reading.
- **The Mac.** The orchestrator runs 5-7 local agents; the load is 28-52 on
  14 cores (MEASURED 2026-11-17, 2026-11-19) against a ceiling of 21. The
  owner's standing permission 14 asks for local loops only with "load
  under its core count", but nothing measures it when an agent is
  spawned.

The ceiling itself is right: tests pass at load 20 and fail at 40-60
(MEASURED 2026-11-06, 2026-11-17). What is missing is admission of new
work against it.

## What Changes

- **A new coder turn also waits at the seat's ceiling** (`coding-loop/FR-618`).
  Beside the bound of `coding-loop/FR-412`, the loop holds a new turn
  while the seat's five-minute load is at or above
  `Gatehouse.HeavyRun.Seat.ceiling/1`, compared by
  `Gatehouse.HeavyRun.Seat.over/2` as `testing/FR-1409` requires. The hold
  names the load and the ceiling. Running turns are never stopped, and a
  machine with no running turn still starts one.
- **One check before a local agent starts** (`testing/FR-1433`). `mix
  gatehouse.heavy room --running N [--json]` reads the same figure and
  ceiling and exits 0 (`room`) or 75 (`held`), with no lock, queue or
  write. With `--running 0` it always answers `room`.
- **The orchestrator asks it before every spawn** (`coding-loop/FR-619`). The
  shipped `lagrange-orchestrator` skill tells the orchestrator to run the
  check before it spawns a local agent, to hold the spawn on 75 and ask
  again when an agent hands back, and never to stop a running agent for
  load.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-resources`: the seat ceiling in a new turn's admission
  (`coding-loop/FR-618`).
- `testing`: the read-only room check (`testing/FR-1433`).
- `coding-loop`: the orchestrator skill's spawn rule (`coding-loop/FR-619`).

## Non-Goals

- Raising or lowering the ceiling: `heavy: [load_per_cpu:]` (1.5),
  `GATEHOUSE_LOAD_PER_CPU` and `GATEHOUSE_SEAT_CPUS` are read, never
  written. Raising it is a loosening and the owner's decision; the audit's
  evidence is against it.
- Changing `slots:` in any `loop_host.exs`, the loop's `load_per_core`, the
  halving of `coding-loop/FR-413` and `coding-loop/FR-605`, or the machine's
  turn slots. The new hold is one more reason to wait, not a new count.
- Stopping, pausing or renicing running turns or agents.
- Gate admission: the heavy queue, the gate slot pool and the offload
  already compare against the ceiling (`testing/FR-1348`,
  `testing/FR-1409`, `admit-a-starved-heavy-run-within-a-bound`).
- Admitting work by memory or disk: `budget-each-loops-machine-share` and
  the slot sizes of `testing/FR-1181` own those.

## Impact

- App lagrange_loop: `Lagrange.Loop.LoadAdmission` (`admit?/3`, a second
  bound), `Lagrange.Loop.HostProfile` (`reading/0` gains the five-minute
  figure and the ceiling).
- App gatehouse: `Mix.Tasks.Gatehouse.Heavy` (`room`),
  `Gatehouse.HeavyRun.Seat` (reused readers),
  `packages/gatehouse/CHANGELOG.md`.
- App gatehouse_openspec: the shipped
  `priv/claude_plugin/skills/lagrange-orchestrator/` skill.
- The loop host gets the turn hold with its next pin; no converge is
  needed.
