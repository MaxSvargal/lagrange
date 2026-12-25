## Context

The lane gate is `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`; the step scheduler is `Gatehouse.Gates`; the watch's limit is `Lagrange.Loop.Limits`; the park answer is `Lagrange.Loop.BaseChanged`.

## Decisions

### D1. The swap bound counts pages moved, only with memory under twice the floor

On 178 on 2026-12-13 the swap was 8191 of 8191 MB with 26.9 GB available. Swapped pages of idle processes do not come back by themselves, so "swap over 50%" alone would refuse every lane run until a person cycles swap. On 2026-12-25 the swap was 99% full with 0 to 7 pages moved a second, and occupancy with `MemAvailable` at 13.8 to 16.1 GB still refused every seat for an hour. So the bound reads traffic: pages swapped in and out over one second from `/proc/vmstat`, over 256 (1 MB/s), while `MemAvailable` is under twice the floor, where a new run would push more out. The second is slept only there. Occupancy refuses nothing; the floor, the pressure and the io bounds stay. Landings and the main prove are not refused, so a train keeps moving.

### D2. First red by its own switch

Fixture suites run with `GATEHOUSE_KEEP_GOING=0` (`Gatehouse.Tests.Lanes`), and their precommits report every red. Keying the precommit's stop on that alone would change them; `GATEHOUSE_PRECOMMIT_FIRST_RED=1` comes only from the lane gate.

### D3. Silence 900 s

A step that collects a subprocess's output prints nothing until it ends; under load a compile can be quiet for minutes. 900 s stops the hung run (the measured red runs end at 650 to 870 s of a 3600 s wall) without reddening a slow step.

### D4. A stopped unit's peak is its highest sample

`testing/FR-1586/S2` wants figures for a run stopped at its wall; a stopped unit's own end never runs, so the peak falls back to the sampler's highest `memory.current`, and the CPU is `-`.

### D5. The removed file comes from the ask

The thrice finding's ask is `inspect({file, message})`; `BaseChanged` reads `{"FILE", ` from the ask, so no new store is needed.

## Forward review

### Related changes

- Builds on `record-each-gate-runs-memory-peak-and-cpu-seconds` (`testing/FR-1586`, the `runs.tsv` row) and `admit-a-lane-gate-run-by-measured-resources` (`deployment/FR-9174`, the admission this floor precedes). The deps fetch with the toolchain's mix is lane `lgloopstop-1213`'s.

### Options

Two-way door: every rule has a switch (`GATEHOUSE_STEP_SILENT_S=0`, `--keep-going`, `LANE_GATE_MEM_FLOOR_MB=0`, `LANE_GATE_SWAP_PAGES_S=0`); the two new `runs.tsv` columns are appended, so a reader of the old columns reads them as before.

### Load and time budget

`stats` reads one `runs.tsv` once: under 1 s for a year of rows. The silence check runs at the scheduler's heartbeat over the running steps. The memory reads are one `/proc/meminfo` per claim and per watch tick.

### Complexity

O(rows) for `stats`; O(running steps) per heartbeat; O(files named in the ask) git calls for a parked run.

### Resource bounds

No new process or store; `runs.tsv` grows by one row per run, as under `testing/FR-1586`.

### Recursion and re-entry

The base-changed answer is once per base commit (`answered_at?`); a silent step is landed once and demonitored.

### Failure and degraded mode

An unreadable `/proc/meminfo` holds nothing; a missing `memory.events` writes `-`; a `systemctl` that cannot list units stops nothing, and the unit's own wall time still ends it.

### Security and tenancy

n/a: the host's own gate user and repository.

### Public interface

`lagrange-lane-gate REPO stats [--since TIME]`; `GATEHOUSE_STEP_SILENT_S`, `GATEHOUSE_PRECOMMIT_FIRST_RED`, `LANE_GATE_MEM_FLOOR_MB`, `LANE_GATE_SWAP_PAGES_S`; `Lagrange.Loop.Limits.memory_hold/1`, `under_memory/3`.

### Observability

`stats` prints per gate kind the green share, p50/p95 and OOM kills; a held claim prints its memory reason; a stopped step prints its silence.

### Second and third step

Order a precommit's steps by their measured run time from `runs.tsv`; quarantine a check red over 90% on main from the same rows.
