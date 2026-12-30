## Why

On a loop host one stalled group ended the work of every other. Ubuntu's stock drop-in makes systemd-oomd judge the
whole `user@UID.service` at 50 % memory pressure. Once any slice below it stalls, oomd ends the leaf units under the
manager one after another for as long as the pressure stays. The watches are marked `avoid`, so the runs, answers,
seats and landings go first, though their slice may not stall at all and ending them relieves nothing.
The role sets which group oomd judges at `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/slices.yml:106`.

## Evidence

- MEASURED 2026-12-24 on 178: `user@1000.service` has `ManagedOOMMemoryPressure=kill`, limit 50 %, and `loop.slice`
  stood at about 9.4 of its 10.09 GB with the larger stall total.
- REPRODUCED 2026-12-24 in transient slices of another account, small limits: the parent judged at 25 %, a watch marked
  `avoid` stalled in one slice, three idle runs in the other. The runs slice's pressure read 0.00 throughout, and
  the three runs were ended at 33, 48 and 63 s. With only the runs slice judged, at 50 %, and five runs over its
  `MemoryHigh`, one run ended at 47 s and four went on.
- `lagrange-runs.slice` carries `ManagedOOMPreference=prefer`. systemd 255 knows `none`, `avoid` and `omit`; the line
  is ignored.
- A run unit starts with `--collect`: after its end `systemctl show` answers `Result=success`, so the watch counted
  a run that oomd ended against the change's own limit.
- The lane gate admits a seat run by the host's `MemAvailable` and never reads the slice's own limit.
- 46 units ended by `oom-kill` on 178 on 2026-12-30, by the orchestrator's count. MEASURED 21:50 to 21:57 that day:
  `lagrange-runs.slice` never reached its own `MemoryMax`: its `memory.events.local` reads `max 0`, `oom 0`, and `high` 10077134, with a peak of
  47588 of 48103 MB. The kills in its tree are of two sorts. Lanes ended at their own `MemoryMax` of 6 GB (8, 5, 5 and
  3 kills in four live lanes). Other units have no limit of their own and no `oom` event, which points to the host
  running out: swap was full (0.4 MB free of 8 GB) and `MemAvailable` was 10.5 to 17.2 GB. The kernel log was not read.
- The same minutes: five answers held 15656, 2261, 2001, 1826 and 907 MB of anonymous memory, a loop 1620 MB, nine lanes 42 to
  1607 MB. A loop start asked the slice and the host for memory; an answer asked for neither. The slice's reading counted a turn at
  1536 MB, and nothing for the runs that had just started and would grow.
- MEASURED 2026-12-30: the answer of 15656 MB was a command that started itself again. At 22:16 its unit held 27845 MB in
  338 BEAMs of about 80 MB, one below the other, and 357 at 22:18. After it was stopped, `MemAvailable` rose from 6674 to 43511 MB.

## What Changes

- **`deployment/FR-9391`: one overrun ends one run.** systemd-oomd judges `lagrange-runs.slice` and not the user manager; the
  watch's units carry `OOMScoreAdjust=500`; a landing's seat run goes after a lane's.
- **`deployment/FR-9392`: the lane gate asks the slice for room**, by the reading of `testing/FR-9330`, less
  the growth that the loops, answers and lanes of the slice still owe.
- **`testing/FR-12282`: a run that has started counts at what it grows to.** The host's room is less by the shortfall of each
  live unit from the median of its kind.
- **`coding-loop/FR-12466`: answers and loops start by one reading of the host's memory, answers first.**
- **`coding-loop/FR-12465`: a unit that outgrew the 8192 MB floor is an inbox item**, since no admission holds it.
- **`coding-loop/FR-12291`: a run ended by memory pressure is a machine fault** and starts again by the path of `coding-loop/FR-273`.

## Non-Goals

- `MemoryHigh` and `MemoryMax` of any slice stay as they are.
- A `MemoryMax` for each run: peaks differ from 2 to 6 GB, so one number ends runs that fit.
- `loop.slice`, `heavy.slice`, `prepush.slice` and `app.slice` are not judged by oomd; their own limits hold them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-9391` and `deployment/FR-9392`.
- `coding-loop`: adds `coding-loop/FR-12291`, `coding-loop/FR-12466` and `coding-loop/FR-12465`.
- `testing`: adds `testing/FR-12282`.

## Metric

- Units of the loop owner ended per memory overrun: 1 (28 in 2 to 3 minutes on 2026-12-24).
- Units ended by `oom-kill` a day on 178: 2 or less (46 on 2026-12-30).

## Impact

- `packages/lagrange_host`: role `loop_host` (`tasks/slices.yml`, `templates/lagrange-runs.slice.j2`,
  `files/lagrange-lane-gate`) and its tests.
- `packages/gatehouse`: `Gatehouse.HeavyRun.Room` and `Gatehouse.Budget.group/2`.
- `packages/lagrange_loop`: `limits.ex`, `watch.ex`, `crashes.ex` and their tests.
