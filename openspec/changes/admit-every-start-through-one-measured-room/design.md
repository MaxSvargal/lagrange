## Inventory (read 2026-12-19 on `dd49d46417d`)

| Change | State | Why it did not hold 178 |
|---|---|---|
| admit-coders-and-agents-by-measured-load (`testing/FR-1433`) | live, 3 of 4 | `heavy room` is load5 vs 1.5 per vCPU, asked only by the orchestrator skill |
| start-work-by-server-load-only (`coding-loop/FR-1922`) | live, 2 of 5 | a turn waits on swap growth only |
| admit-a-gate-run-by-cpu-pressure-and-free-memory (`deployment/FR-1586`) | live, 2 of 4 | lane gate only; per account |
| admit-a-lane-gate-run-by-measured-resources (`deployment/FR-9174`) | approved, 0 of 3 ticked, code shipped | lane gate only; no IO; per-account owed cores |
| admit-every-gate-run-through-one-seat | live, 5 of 8 | gate runs only |
| bound-a-heavy-runs-schedulers-by-its-budget | live, 4 of 6 | sizes a run, admits nothing |
| count-a-hosts-effective-cores-in-its-load-rules (`deployment/FR-538`) | live, 2 of 4 | lane gate only; `Seat.cpus/0` still counts stolen vCPUs |
| steady-by-default-and-judge-overload-by-pressure | approved, 0 of 7 | never wired |
| relieve-the-loop-host-under-load | approved, 0 of 4 | never wired |
| settle-one-seat-admission-against-the-built-gate-queues | approved, 0 of 2 | never wired |
| 2026-11-17-admit-loop-turns-by-measured-load | archived | replaced by FR-1922's swap-only rule |

## Decisions

- D1. The decision lives in `Gatehouse.HeavyRun` beside `Seat`, since every
  package that starts work already depends on gatehouse.
- D2. Costs per kind (cores, MB): turn 1/1536, lane 4/3072, gate 4/6144,
  heavy 8/8192; gate and heavy are the lane gate's measured peaks
  (`LANE_GATE_PEAK_MB_LIGHT`, `_HEAVY`). Bounds: CPU `some avg60` 20 (the
  lane gate's `LANE_GATE_CPU_PRESSURE`), IO `full avg60` 10, reserve 4096 MB.
- D3. The room is `/tmp/gatehouse-room`, mode 1777: host-wide across
  accounts, where the state directory is per account. A waiter is a file
  `CLASS-ORDER-AT-PID`; a gone process holds no place.
- D4. Rank from existing data: a change with `priority: 0` is class 0; a
  change an open change waits on is class 1; `priority: N` class 2 order N;
  else class 3, also a lane without `--change`. Owner holds live in the
  loop's store and keep a change from being picked before it asks.
- D5. A loop turn ranks as product work (class 2) and does not queue a file:
  it re-asks each poll and waits behind better-ranked waiters.
- D6. The lane gate's shell admission (`deployment/FR-9174`) stays; it
  already counts steal as busy. Calling mix from it per claim would cost a
  VM start per attempt; folding it in is left open.
- D7. IO pressure holds a gate or heavy start at 10 and a lane at 35
  (`deployment/FR-9362`), never a turn: on 2026-12-20 178's spinning disk
  held `full avg60` at 25-57 from seat runs, the room held every turn and
  both loops were silent 70 minutes while the seat runs went on (hotfixes
  `eb3c76d89a4`, `7d5e70f3ede`).

## Measurements

- MEASURED 2026-12-19 on 178, read only: CPU `some avg60` 32.45, IO `full
  avg60` 11.76, `MemAvailable` 29.1 GB, swap in use 6.4 GB, load5 158 on 64.
- MEASURED 2026-12-19 on 178, two `/proc/stat` readings 2 s apart: steal
  21.8%, IO wait 8.0%, idle 16.6% of 13255 ticks: 10.6 idle vCPUs of 64.
- Before: `heavy room` answered `held` on load only; a turn and `lane.new`
  started regardless. After: on the same reading every kind is held by CPU
  pressure 32.45, then IO pressure 11.76 (`testing/FR-9330/S1`, `S3`).

## Forward review

### Related changes

- Extends and replaces the admission rules of the Inventory above: `admit-coders-and-agents-by-measured-load` (`testing/FR-1433`), `start-work-by-server-load-only` (`coding-loop/FR-1922`), `admit-a-gate-run-by-cpu-pressure-and-free-memory` (`deployment/FR-1586`), `count-a-hosts-effective-cores-in-its-load-rules` (`deployment/FR-538`).
- Leaves `admit-a-lane-gate-run-by-measured-resources` (`deployment/FR-9174`) in place (D6); `steady-by-default-and-judge-overload-by-pressure` and `settle-one-seat-admission-against-the-built-gate-queues` are never wired and are superseded by this decision.

### Options

Two-way door: one function and a host-wide directory of waiter files; removing the calls restores today's rules, and no stored data or schema changes.

### Load and time budget

One read each of `/proc/pressure/cpu`, `/proc/pressure/io`, `/proc/meminfo` and two of `/proc/stat` 2 s apart per decision, under 3 s; a waiter re-asks each poll.

### Complexity

O(w) in the waiters of the room for the rank, w under 50 on 178 today.

### Resource bounds

No process: one file per waiter in `/tmp/gatehouse-room`, removed on start; a file of a gone process holds no place (D3), so a crash leaves a file the next ask ignores.

### Recursion and re-entry

A start admitted by the room does not ask it again; a gate or commit run inside an admitted lane asks as kind `gate`, which waits behind nothing it holds itself, since its own waiter file is gone once it started.

### Failure and degraded mode

A start that does not fit waits and says why; it never fails, and running work is never touched. An unreadable `/proc` file counts as room, so a host without PSI admits as today.

### Security and tenancy

n/a: reads host counters only; the room directory is mode 1777 and holds no secret, only rank and pid.

### Public interface

New `Gatehouse.HeavyRun.Room.held/3` and `mix gatehouse.heavy room --kind KIND`; `mix gatehouse.lane.new` waits before it creates the worktree; existing `heavy room` callers keep their answer shape.

### Observability

Each held start prints the bound it is over; the change's metric counts starts admitted while CPU pressure is over its bound, alarm when non-zero.

### Second and third step

Fold the lane gate's shell admission (D6) into the same decision; at 10x waiters, rank once per poll from one directory listing.
