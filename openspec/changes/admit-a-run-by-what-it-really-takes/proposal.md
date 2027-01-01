## Why

MEASURED 2027-01-01 02:30 MSK on the loop host (64 cores, 64 GB, `lagrange-runs.slice` with 47104 MB of `memory.high`): 1 of 12 check seats was held and 18 light runs waited, up to 4 hours, with 23 GB of `MemAvailable` and a memory pressure of 0.01. The refusal read "17480 MB of its 47104 MB less the reserve 4096 MB and 16170 MB still due to admitted runs, under the 6144 MB of resher mix". Three counts of `slice_short` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1971`) were too high or could not be explained:

- Four idle loops of 67 to 230 MB and one answer owed 7500 MB together, each the 1536 MB of a whole turn, though they waited on a gate or a model.
- The first run of a kind with fewer than ten rows counted at the fixed 6144 MB, while the 95th percentile of all light runs of the same repository was about 1100 MB.
- 16 of the last 40 `mix test` rows held no OOM figure, most with exit 1, so they counted at 6144 MB and nothing said why they ended.

## What Changes

- **`deployment/FR-12307`** (modified): a run the host ended for memory says so in its log and its row, where it read as a plain red. It counts at the fallback as before.
- **`deployment/FR-12301`** (modified): a light run of a kind with too few rows counts at what the repository's whole light runs took, before the fixed fallback.
- **`testing/FR-12282`** (modified): idle loops and answers owe the growth of the turns that can start next to the reserve, not all of them a whole turn each.

## Non-Goals

- The reserve, the memory floor, the pressure bounds and the fixed fallbacks stay as they are.
- A cut run is not counted lower: its rows are runs that ended for memory, see `design.md`.
- The exit code of a run the host ended for memory stays 1.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: MODIFIED `deployment/FR-12301`, MODIFIED `deployment/FR-12307`.
- `testing`: MODIFIED `testing/FR-12282`.

## Impact

- `lagrange_host`: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`.
- `gatehouse`: `Gatehouse.HeavyRun.Room` in `packages/gatehouse/lib/gatehouse/heavy_run/room.ex`.
- Hosts: a converge of the loop hosts and the check hosts, and the runtime of the loop hosts, whose turns ask by the same rule.

## Consumers

- The lanes and loops of a host whose memory is free while its loops idle: light checks start instead of waiting for hours.
  Cost: when every loop starts a turn in the same minute, their growth takes the reserve too.
  Escape hatch: `LANE_GATE_PEAK_MB_LIGHT` and `LANE_GATE_MEM_RESERVE_MB` of the host's gate settings.

## Metric

| Item | Baseline (2027-01-01 02:30) | Target |
|---|---|---|
| Memory the idle loops and the answer owe | 7500 MB | 3404 MB |
| Room left for a claim after the reserve and the growth due | none, 2786 MB short | 1310 MB |
| Longest wait of a light run with a seat free and pressure under 1 | 4 h | 30 min |
