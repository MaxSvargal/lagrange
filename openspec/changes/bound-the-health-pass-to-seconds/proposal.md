## Why

On 2026-12-12 at 07:31 the health pass of 178 (`lagrange-health.service`, every 2 min by `deployment/FR-1616`) sat in its first `ExecStartPre`, `lagrange-health-units /run/lagrange-health gate dev1bel dev2bel dev3bel`, for the whole of its 10 min `TimeoutStartSec`. It was killed at 1.2 GB of memory, and the next pass started at 07:51. The step was in `du -sxb /home/gate/lane-gate/lagrange-17`. `seatdisk()` (`coding-loop/FR-2242`) runs `timeout 600 du -sxb` and `git count-objects -v` over every lane-gate seat clone of every account on every pass: about 50 clones under `/home/gate/lane-gate` alone, on ext4, under load 50 to 80 of 64. `/run/lagrange-health` held 215 orphaned `.seatdisk-gate.PID` pairs, one per killed pass. Each was written about 9.5 min after its pass began. The owner's ruling: one pass takes seconds, not minutes. The record is in design.md, `## Evidence`. The seat walk is `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units:183`.

The pass also crosses the network or walks a tree:

- `seats()`, `killed()` and `checkload()` call ssh with `timeout 60`, and `checkhost()` with `timeout 30` (`coding-loop/FR-1920`, `deployment/FR-1692`, `deployment/FR-1686`, `coding-loop/FR-2169`).
- `restarts()`, `sysrestarts()` and `progress()` read the journal, two to three reads per unit (`deployment/FR-1686`, `deployment/FR-2629`, `coding-loop/FR-1957`).
- `lagrange-agent-share-access` runs `find` over every account's session-record tree (`coding-loop/FR-1955`).
- `mix lagrange.loop health` fetches `origin/green` first (`coding-loop/FR-1915`).

`coding-loop/FR-2633` (approved, `spare-the-loop-hosts-disk-in-the-health-and-converge-walks`) measures a seat at most once an hour. It still measures inside the pass, and it was not yet built on 178. No requirement bounds the pass's own time.

## What Changes

- **A pass is bounded to seconds (`deployment/FR-2637`).** The pass's collector runs only the steps that answer at once: failed, timers, agents, bare (`deployment/FR-2625`), lasterr, builds and fallback. Each step runs under `LAGRANGE_HEALTH_STEP_SECONDS` (5). A step past that wall becomes its scope's `unread` file, with "timed out after N s". The collector runs under `timeout 20`. The service's `TimeoutStartSec` is `lagrange_health_wall` (5min), not 10min, and bounds `mix lagrange.loop health`. That command's own boot is not rewritten here.
- **Walks and network probes run beside the pass.** `lagrange-health-units --probe` (`lagrange-health-probe.service`, 1 min after the last run ended) writes restarts, units, seats, killed, checkload and checkhost. The same service grants the session records (`coding-loop/FR-1955`) and fetches the steward checkout's `origin/green` (`coding-loop/FR-1915`). `lagrange-health-units --disk` (`lagrange-health-disk.service`, 10 min after the last run ended) writes seatdisk, one tree at a time, with `coding-loop/FR-2633`'s hourly cache and the 600 s per-tree timeout. Both run at Nice=19 and IOSchedulingClass=idle. Each probe and line keeps its format, and no check is dropped.
- **A late probe or a failed pass is a finding.** Each mode stamps `DIR/.stamp-probe` or `DIR/.stamp-disk` when it ends. The pass writes `slow-host.txt` with a line for each stamp older than its bound (600 s and 10800 s). It adds `pass ended RESULT` when the previous pass's `SERVICE_RESULT`, written by `ExecStopPost`, is not success. `Lagrange.Loop.HealthPass.Units` raises one `health:slow:KIND` per line.

## Non-Goals

- Rewriting the steps of `mix lagrange.loop health` itself. Its local git reads (landed drafts' `git grep`: 0.29 s on 178) stay. Its boot is measured in design.md.
- Changing `deployment/FR-1616`'s 2 min period.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-2637` (added), beside `deployment/FR-1616`, `coding-loop/FR-2242` and `coding-loop/FR-2633`.

## Metric

- Wall time of the pass's collector on 178: 600 s and killed, on 2026-12-12 at 07:31, load 42 to 55. Target: under 3 s at load 50 to 80. Measured 1.6 s at load 70 to 74, run as an unprivileged account.
- Memory of the pass's collector: 1.2 GB. Target: under 50 MB. Measured 7 MB.

## Impact

- `lagrange_host`: `priv/ansible/roles/loop_host/files/lagrange-health-units`, `tasks/health.yml`, `defaults/main.yml`, `templates/lagrange-health.service.j2`, new `templates/lagrange-health-{probe,disk}.{service,timer}.j2`.
- `lagrange_loop`: `lib/lagrange/loop/health_pass/units.ex`, `lib/lagrange/loop/health_pass/delivery.ex`.
- Tests: `packages/lagrange_host/test/loop_host_health_test.exs`, `loop_host_health_seat_disk_test.exs`, `loop_host_health_system_restarts_test.exs`, `loop_host_kill_shield_test.exs`, `loop_host_agent_share_test.exs`; `packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs`.
