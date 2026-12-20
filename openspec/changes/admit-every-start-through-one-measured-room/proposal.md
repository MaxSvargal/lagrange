## Why

On 2026-12-19 the loop host 178 (64 vCPU, 62 GB) ran at load 197 with CPU
pressure `some` 30%, IO pressure `full` 21-23%, steal 31-36% and 5.7 of 8 GB
swap, and gave 114 DBConnection errors an hour. Eleven admission changes
exist (`design.md`, "Inventory"); none held the host near 1x cores, because:

- a loop turn is admitted on swap growth alone (`coding-loop/FR-1922`,
  `Lagrange.Loop.Room`, `packages/lagrange_loop/lib/lagrange/loop/room.ex:12`):
  CPU, IO and memory never hold a turn;
- `mix gatehouse.lane.new` and its first compile ask nothing, so the
  orchestrator's lanes bypass every rule;
- the loop's seat rule reads the load net of steal (`coding-loop/FR-523`),
  which makes a host losing a third of its CPU to the hypervisor look emptier;
- `mix gatehouse.heavy room` and the heavy queue compare only the
  five-minute load with 1.5 per vCPU, counting stolen vCPUs as present;
- no rule reads IO pressure, and none orders waiting starts by value.

## What Changes

- One decision, `Gatehouse.HeavyRun.Room.held/3` (`testing/FR-9330`), for a
  start of kind `turn`, `lane`, `gate` or `heavy`: CPU pressure `some avg60`,
  idle cores with steal and IO wait busy, IO pressure `full avg60`, and
  `MemAvailable` less the swap in use, each against the kind's cost.
- A host-wide waiting room (`testing/FR-9331`) ranked by value: a landing or
  a fix first, then a change others wait on, then product work by roadmap
  `priority`, then the rest; a deferred change takes no place. A start that
  does not fit waits; it never fails, and running work is never touched.
- `mix gatehouse.lane.new` waits its turn there before it creates the
  worktree (`testing/FR-9332`); `heavy room --kind` and the heavy queue's
  local admission ask the same decision.
- A loop turn asks it beside the swap check (`coding-loop/FR-9333`).

## Impact

`packages/gatehouse` (`Gatehouse.HeavyRun.Room`, `Gatehouse.HeavyRun.Queue`,
`mix gatehouse.heavy`, two knobs), `packages/gatehouse_openspec`
(`mix gatehouse.lane.new`, `Gatehouse.OpenSpec.Roadmap` rows carry
`priority`), `packages/lagrange_loop` (`Lagrange.Loop.Room`). The stopgap in
the orchestrator's `launch.sh` that waits while load5 is over 1.5x cores is
no longer needed.
