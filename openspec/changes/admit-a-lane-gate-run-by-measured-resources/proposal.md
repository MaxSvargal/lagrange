## Why

The owner, 2026-12-11: the lane gate admits a run by measured resources, not a fixed seat count. The loop host 178 (64 vCPU, 62 GB, steal about 25%) swings between idle seats and memory thrash (memory PSI `full avg60` 39%, swap full, `systemd-oomd` killing loops) at `LANE_GATE_SEATS` 10 to 16. The admission is `refusal()`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1706`.

The specs that hold the lane-gate admission today:

- `deployment/FR-527` (`openspec/specs/deployment/spec.md`): heavy gates leave one of `LANE_GATE_SEATS` seats to light runs; a light run is refused for seats only when every seat is held. It stays: the seat count becomes the ceiling only.
- `deployment/FR-017` (`openspec/specs/host-hardening/spec.md`): memory pressure kills the build or the sandbox, never the platform. The lane gate should not start the run that brings that kill on.
- In open drafts, built: `deployment/FR-538` (`count-a-hosts-effective-cores-in-its-load-rules`), the effective cores of the load rules; `deployment/FR-1586` and `deployment/FR-1587` (`admit-a-gate-run-by-cpu-pressure-and-free-memory`), CPU pressure `some avg60` under `LANE_GATE_CPU_PRESSURE` and `MemAvailable` over the run's peak plus `LANE_GATE_MEM_RESERVE_MB`; `testing/FR-1571` (`admit-check-host-gate-runs-by-their-measured-cost`), a reservation of measured costs against the cores; `deployment/FR-2027` (`give-a-landing-gate-its-own-idle-floor`), a landing's own idle floor; `deployment/FR-9173` (`cut-the-seat-overhead-of-the-loop-host`), the run's budget weight. `LANE_GATE_LOAD_PER_CPU` and `LANE_GATE_PEAK_MB_*` are only in those drafts.

None of them reads memory pressure, and the CPU tests are proxies: `some avg60` lags a minute and says nothing of free cores; the cost reservation sums costs at admission, so a host whose runs idle on I/O still counts them as busy, which is the idle-seat half of the swing.

## What Changes

- **`deployment/FR-9174`: a claim is admitted by measured resources.** While `/proc/pressure/memory` and two `cpu` readings of `/proc/stat` are readable, a claim is admitted only while the memory pressure `full avg10` is under `LANE_GATE_MEM_FULL_AVG10`, `MemAvailable` less the reserve holds the run's peak of `deployment/FR-1586` (without its growth still due), and the idle cores (idle and iowait ticks, steal busy) less the cores still due to admitted runs cover the run's measured weight. These replace the cost reservation, the CPU pressure bound, the idle floor and the load ceiling on that path; the seat count and `LANE_GATE_LAND_SEATS` stay. A refusal is "the host is busy", so a waiting run waits as before (detached queue, a landing's `--wait`, the filler's pause, `lagrange-lane-run --wait`), never fails.
- **`deployment/FR-9175`: the bound is a role setting.** `lagrange_loop_lane_gate_mem_full_avg10` (default 5) is written into `lane-gate-REPO.env`; the weights stay in `lagrange_loop_lane_gate_budget`.

## Non-Goals

- Raising or deriving `lagrange_loop_lane_gate_seats`: each seat is a clone on disk. 178's inventory keeps its ceiling; `derive-a-hosts-gate-settings-from-its-facts` sizes it.
- Making an attached lane claim with `--wait` wait for the host in the entry (`coding-loop/FR-2229/S3` refuses it); `lagrange-lane-run --wait` already asks again.
- `lagrange-filler` and `lagrange-mix`'s own fallback ceiling keep their rules.

## Capabilities

- `deployment`: adds `deployment/FR-9174` and `deployment/FR-9175`.
