## Context

See proposal.md, Why. Read on base `79ad306af9`: `refusal()` in `lagrange-lane-gate` checks seats, then `cost_fits` (`testing/FR-1571`), then `host_busy` (`deployment/FR-1586`: CPU pressure, else floor and ceiling, then `MemAvailable`).

## Decisions

- D1. One path, engaged by the readings. The measured admission runs while `/proc/pressure/memory` (`LAGRANGE_LANE_GATE_MEM_PRESSURE`) and two `/proc/stat` readings are readable, under the rule of `deployment/FR-1586` that a test naming the load file reads no other host file it does not name. Otherwise the rules of `FR-1586`, `FR-538` and `FR-1571` decide as before. Every Linux host with PSI takes the new path.
- D2. Order: memory pressure, then memory, then CPU. Thrash hurts every run on the host; a CPU wait only slows.
- D2a. Memory is `MemAvailable` less the reserve against the run's peak, without the growth still due of `FR-1586`. On 178, 2026-12-11, claims were refused with "MemAvailable 38352 MB less 37080 MB still due to admitted runs leaves 1272 MB": each admitted run reserves its largest recent peak less its current use for its whole life, the idle-seat half of the swing. A burst is held back by the cores still due (D4) and thrash by the memory pressure bound.
- D3. Idle cores are the vCPUs times the idle and iowait share of all ticks (user to steal) between two readings. Steal is busy: a stolen tick is one no run got. iowait is idle: a core waiting on I/O takes a runnable task.
- D4. The cores still due. A run admitted a second ago has not used its cores yet, so the next claim would see them idle. Each admitted run owes its cost (its gate's budget weight when it has no history) less its unit's `CPUUsageNSec` over its seconds since admission, at least 0, the CPU twin of the memory growth still due of `FR-1586`. Across the account's repositories, as the host's cores are.
- D5. The weight is the measured cost of `FR-1571` (median CPU seconds over wall seconds of the last five runs of the gate), else the gate's budget weight (`LANE_GATE_LIGHT_WEIGHT` 4, `LANE_GATE_HEAVY_WEIGHT` 13 of `FR-9173`), the scheduler count the run is given. One budget sizes both.
- D6. A light landing (`--class land` or `main`) needs at most its floor, `LANE_GATE_LAND_FLOOR` (`FR-2027`); `LANE_GATE_LAND_SEATS` still keeps seats for landings.
- D7. The readings. The first is the account's last reading in `LANE_GATE_LOGS/cpu.stat` when under a minute old and at least half a second of ticks behind, else one taken a second before. A claim in a waiting loop costs no sleep, and the share is over the time since the last claim.
- D8. `full avg10`, not `avg60`: the bound must lift soon after a kill frees memory. Default 5: a healthy host reads 0, 178 in thrash read 39 (avg60).
- D9. The facts of `admission` gain `memory full avg10=F`, so the train sees the reading it waits on.

## Risks

- The `:local_play` tests that name no load file read the real host's PSI and `/proc/stat`, as they read its `MemAvailable` since `FR-1586`; a test host under memory pressure refuses them.
- A burst of claims inside one second shares one idle reading; D4 bounds it to the runs admitted, each owing its weight.

## Fault-injection plan

- `lagrange-lane-gate` `idle_cores`: count steal as idle (`d[5] + d[6] + d[9]`); S3 admits.
- `lagrange-lane-gate` `cpu_due`: return 0; S3 admits.
- `lagrange-lane-gate` `measured_busy`: drop the memory pressure test; S2 starts the run.
- `lane-gate.env.j2`: drop `LANE_GATE_MEM_FULL_AVG10`; `FR-9175/S1` fails.

## Forward review

### Related changes

`count-a-hosts-effective-cores-in-its-load-rules` (`deployment/FR-538`), `admit-a-gate-run-by-cpu-pressure-and-free-memory` (`deployment/FR-1586`, `FR-1587`), `admit-check-host-gate-runs-by-their-measured-cost` (`testing/FR-1571`), `give-a-landing-gate-its-own-idle-floor` (`deployment/FR-2027`) and `cut-the-seat-overhead-of-the-loop-host` (`deployment/FR-9173`): their rules decide when the readings of D1 are missing; this change reuses their cost, floor and weight.

### Options

Two-way door: the measured path engages only while its readings are readable (D1), and dropping it restores the rules of `FR-1586`, `FR-538` and `FR-1571`. Rejected: a lower fixed `LANE_GATE_SEATS`, which leaves cores idle when runs wait on I/O.

### Load and time budget

One read of `/proc/pressure/memory`, `/proc/meminfo` and `/proc/stat` per claim, and one `systemctl show` per admitted run for its `CPUUsageNSec`; at most one second of sleep when the account's last reading is stale (D7).

### Complexity

Linear in the runs admitted on the account: one cores-still-due term each (D4).

### Resource bounds

One `cpu.stat` line per account in `LANE_GATE_LOGS`, rewritten whole on each claim. No new process stays behind a claim.

### Recursion and re-entry

None: a claim reads, decides and exits. Two claims in the same second share one reading, and D4 counts each run they admitted.

### Failure and degraded mode

An unreadable PSI or `/proc/stat` file falls back to the rules of `FR-1586`, `FR-538` and `FR-1571` (D1). A refusal exits 75 with the reading, as a refusal for load does today.

### Security and tenancy

Unchanged: the entry reads host files any account may read and the account's own units only.

### Public interface

New settings `LANE_GATE_MEM_FULL_AVG10` (default 5) and `LAGRANGE_LANE_GATE_MEM_PRESSURE` (the PSI file, for tests), written by `lane-gate.env.j2`; the `admission` facts gain `memory full avg10=F` (D9).

### Observability

Each refusal names the reading it waited on, and the `admission` facts carry the memory pressure the train sees (D9).

### Second and third step

Admit by measured I/O pressure once the disk walks are bounded; move the readings into a sampler shared by the lane gate and `lagrange-mix`.
