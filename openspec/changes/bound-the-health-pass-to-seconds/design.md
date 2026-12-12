## Evidence

- MEASURED 2026-12-12 07:35 to 07:41 on 178, load 42 to 55 of 64: `lagrange-health.service` stayed `activating (start-pre)` from 07:31:47, in `du -sxb -- /home/gate/lane-gate/lagrange-17`. Its memory grew from 612 MB to 1.2 GB. It was killed at 10 min, and the next pass started at 07:51:47. `/run/lagrange-health/heartbeat.txt` was 24 min old at 07:35.
- `/run/lagrange-health` held 215 `.seatdisk-gate.PID{,.err}` pairs. In each, the `.err` (step start) and the last write are about 9.5 min apart, for example 13:22:54 to 13:32:12.
- MEASURED 2026-12-12 07:50, load 70 to 74: the new pass mode for `gate dev1bel dev2bel dev3bel`, run as `dev3bel`, took 1.58 s, 1.56 s and 1.72 s, at 7168 KB maximum RSS. As root it adds the timers read of four user managers.
- MEASURED 2026-12-12 07:53, load 64: a no-op `mix run --no-start` boot with the plain `/usr/local/bin/mix` took 3.80 s. Through the loop host's routing `mix` wrapper (`deployment/FR-1676`) it took 41 to 66 s. The steward's `mix` on its login PATH decides which one the pass pays for. `mix lagrange.loop status` took 69 to 85 s at load 8 on dev1 (measurements.md, `coding-loop/FR-509`), so the main command may be the larger cost. A 30 s wall over it would kill every pass silently: no finding would be raised and the heartbeat would still be written. So the tight walls are the collector's 20 s and its steps' 5 s. The pass's 5 min wall turns an overrun into `health:slow:pass` on the next pass. Measure the main command after the converge.

## Decisions

- One script with three modes keeps every probe's code and file format in one place. Only the caller changes.
- Each slow run writes one stamp when it ends, whatever its probes found. A probe's own failure is already a line (`unread`, `unreachable`, a checkhost streak). A stamp only says the run happened.
- A missing stamp is written with the pass's time, so a reboot or the first converge waits one bound before it alerts.
- The pass's own overrun cannot appear in its own failed list: the next pass's collector sees it `activating`. So `ExecStopPost` keeps `SERVICE_RESULT` for the next pass. The heartbeat that `coding-loop/FR-1956` watches still ends the collector.
- `IOSchedulingClass=idle` can starve the disk walk on a disk at 50% iowait. A starved walk is `health:slow:disk` after 3 h, not a stalled pass.
