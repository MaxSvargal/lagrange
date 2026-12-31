## Context

`lagrange-lane-gate` and `Gatehouse.HeavyRun.Room` admit a run while the room of `lagrange-runs.slice`, less a reserve and the growth still due, pays for it. The aim stays: no run is ended for memory, and the slice stays under its limit.

## Decisions

### 1. Rows with no OOM figure and exit 1 are runs the host ended for memory

A run that ends by itself, red or green, always writes its cost: the unit's shell reads it after the run's own exit. So no whole run is lost. What does not write it is a unit that is ended as a whole. The unit has the default `OOMPolicy=stop`: one process ended by the kernel's or systemd's OOM killer ends all of it, the shell with it. `systemd-run --wait` then answers 1 for every result other than `exit-code` and `signal` (systemd 255, `src/run/run.c`), which is why the row reads as a red. 129, 124 and 143 are the entry's own stops: a client that left, the wall time and a TERM.

These runs were cut, so they keep the fallback of `deployment/FR-12307`: counting them at what they held when they were ended would admit more of what ran out of memory. The repair is that the host's own words are kept: `systemd-run` runs without `--quiet`, its `Finished with result: oom-kill` stands in the run log, and the row holds 1 in its OOM column, which `stats` counts. A row with `-` and exit 1 that stays after this change has another cause, and its log names it.

Not verified on the host: the journal of its units would show the same count (`journalctl --user`, `Failed with result 'oom-kill'`).

### 2. The repository's whole light runs come before the fixed fallback

Whole means 0 in the OOM column, or no such column. With fewer than ten rows of its kind a light run counts at the larger of two figures: the 95th percentile of the repository's last 40 whole light runs, and that of the few rows its kind has, a cut one at the fallback. So a kind whose first run was ended for memory does not start again at the low figure. A heavy run keeps its fallback.

### 3. The reserve pays for the turns that start together

An idle loop holds no turn, and each turn asks the same reading for room before it starts (`coding-loop/FR-1922`). So the growth that can come at once is not a whole turn of every loop. The rule per kind, from figures the host already has:

due = the larger of
- the largest shortfalls, one more of them than units that already hold the kind's memory, and
- all shortfalls together, less the reserve.

The units that hold a turn's memory now are the measured share of loops that run a turn at once; the one more is the turn that starts next. For lanes and seats, whose memory is the median of the live ones, at least half hold it, so nothing changes for them.

| Case | Before | After |
|---|---|---|
| 2027-01-01 02:30, five units short of 7500 MB | 7500 MB due, 2786 MB short of any claim | 3404 MB due, 1310 MB left |
| Loops of 67, 100, 150 and 230 MB, an answer of 300 MB | 6833 MB | 2737 MB |
| Three idle loops of 100 MB | 4308 MB | 1436 MB |
| Two units of 4000 MB, an answer of 100 MB | 3900 MB | 3900 MB |

The bad case, every loop starts a turn in the same minute: they grow by all shortfalls together, which is never more than the MB due and the reserve. The slice then stands at its limit and not over it, where before the reserve was left. Turns after the first ones wait, since each asks for the room of a turn above the reserve. What is lost is the margin for a run that takes more than its 95th percentile in that same minute.

In the reading above a light Lagrange run of about 1100 MB is admitted. A RESHER run counted at 6144 MB still waits: 8670 MB were due to the seat's own run, and its rows are cut runs.

Not taken: the units' `memory.peak`, which holds the page cache and a turn that ended long ago, and says nothing about how many run at once; and charging nothing for an idle loop, which leaves the bad case unpaid once there are more than four loops.

## Risks

- `Gatehouse.HeavyRun.Room` on a host's older runtime counts more than the gate does: its turns wait longer, none starts too early.
