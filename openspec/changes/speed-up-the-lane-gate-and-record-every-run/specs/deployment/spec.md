## ADDED Requirements

### Requirement: `deployment/FR-9335` - every lane-gate run records its wait and OOM, and `stats` sums the runs

Each row a lane-gate run appends to `runs.tsv` under `testing/FR-1586` SHALL carry two more columns: `wait_s`, the seconds from the entry's start to its unit's start, and `oom`, the `oom_kill` count of the unit's `memory.events` read inside the unit at its end, `-` when unread. `lagrange-lane-gate REPO stats [--since TIME]` (also `--stats`) SHALL read the rows of REPO since TIME (default the last 24 hours, UTC) and print `lane-gate: runs of REPO since TIME`, then per gate kind (the gate up to its first `:`) one line `KIND: N runs, G% green, run p50 A s p95 B s, wait p50 C s p95 D s, K OOM-killed`, a run counted OOM-killed when its `oom` is over 0 or its exit is 137; with no row it SHALL print `lane-gate: no run of REPO recorded since TIME`. It SHALL take no seat and exit 0, or exit 2 naming a TIME that is not a UTC time.

#### Scenario: stats sums each gate kind of the repository {#deployment/FR-9335/S1}
- **GIVEN** `runs.tsv` with two `files:` rows of demo (exit 0 and 1, wall 30 and 90 s, wait 5 and 50 s, the second OOM 1), two `precommit` rows (exit 137 and 1), a row of the day before and a row of another repository
- **WHEN** `lagrange-lane-gate demo stats --since 2026-12-13` runs
- **THEN** it prints `files: 2 runs, 50% green, run p50 30 s p95 90 s, wait p50 5 s p95 50 s, 1 OOM-killed` and a `precommit` line with 2 runs, 0% green and 1 OOM-killed, and nothing of the other rows

### Requirement: `deployment/FR-9336` - a lane run stops at its first red

A lane-gate run of class `lane` sent without `--keep-going` SHALL run with `GATEHOUSE_KEEP_GOING=0` and `GATEHOUSE_PRECOMMIT_FIRST_RED=1` in its unit, so its precommit starts no step past its first red (`testing/FR-9174`). A run of class `land` or `main`, or one sent with `--keep-going`, SHALL NOT get them. A row's own `LANE_GATE_ENV` setting SHALL win.

#### Scenario: a lane run stops at its first red {#deployment/FR-9336/S1}
- **WHEN** a lane precommit runs with no `--keep-going`
- **THEN** its `mix precommit` runs with `GATEHOUSE_KEEP_GOING=0` and `GATEHOUSE_PRECOMMIT_FIRST_RED=1`

#### Scenario: --keep-going goes on {#deployment/FR-9336/S2}
- **WHEN** a lane precommit is sent with `--keep-going`
- **THEN** its `mix precommit` runs with `GATEHOUSE_KEEP_GOING=1` and no `GATEHOUSE_PRECOMMIT_FIRST_RED`

### Requirement: `deployment/FR-9337` - a lane claim waits while memory is short

While `/proc/meminfo` (or `LAGRANGE_LANE_GATE_MEMINFO`) is readable, a claim of class `lane` that is not a main prove SHALL be refused as a host refusal, before the measured admission: with `MemAvailable A MB under the floor F MB; the host is busy` while `MemAvailable` is under `LANE_GATE_MEM_FLOOR_MB` (default 8192), else with `N pages swapped in 1 s, over the bound B, with MemAvailable A MB under T MB; the host is busy` while the pages swapped in and out over one second (`/proc/vmstat`, or `LAGRANGE_LANE_GATE_VMSTAT`) are over `LANE_GATE_SWAP_PAGES_S` (default 256) and `MemAvailable` is under twice the floor. How full the swap is SHALL refuse nothing. 0 SHALL turn a bound off. A landing SHALL NOT be refused by this rule.

#### Scenario: a short host holds a lane claim back {#deployment/FR-9337/S1}
- **GIVEN** `MemAvailable` 4000 MB, then 12000 MB with 257 pages swapped in a second, then 30000 MB with the same traffic
- **WHEN** `lagrange-lane-gate demo admission precommit` runs each time
- **THEN** the first two wait, naming the floor and the swap traffic, and the third admits

#### Scenario: a full, still swap holds nobody back {#deployment/FR-9337/S2}
- **GIVEN** `MemAvailable` 13769 MB, 2 MB of 8191 MB swap free and 7 pages swapped in a second
- **WHEN** `lagrange-lane-gate demo admission precommit` runs
- **THEN** it admits

### Requirement: `deployment/FR-9338` - the lane gate stops only a loaded seat unit

`lagrange-lane-gate` SHALL stop the seat unit of a dead or stale holder only while `systemctl --user list-units --all` lists it, and SHALL read a running unit's `ControlGroup` only once it is listed, so the user manager never looks for the file of a collected transient unit ("Failed to open .../transient/UNIT.service").

#### Scenario: a dead holder's collected unit is not stopped {#deployment/FR-9338/S1}
- **GIVEN** seat 1's lock held by a dead pid and its unit not listed
- **WHEN** a precommit claims a seat
- **THEN** it runs on seat 1, and no `systemctl --user stop lagrange-lane-gate-demo-1` runs

### Requirement: `deployment/FR-9394` - a converge installs the gate scripts before a setup asks them for a seat

The `loop_host` role SHALL write `lagrange-lane-gate`, `lagrange-mix-seat`, `lagrange-seat-fetch` and `lagrange-killshield` before it runs the loop owner's profile, checkouts and setup, so the setup's `mix lagrange.loop` is admitted by the rules of the commit being converged.

#### Scenario: a changed admission rule reaches a busy host {#deployment/FR-9394/S1}
- **GIVEN** a host whose installed `lagrange-lane-gate` refuses every lane claim by a rule the converged commit replaced
- **WHEN** the role runs with a setup due
- **THEN** the new entry is in place before the setup claims a seat
