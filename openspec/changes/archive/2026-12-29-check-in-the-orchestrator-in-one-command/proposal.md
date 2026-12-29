## Why

Each orchestrator check-in on the loop host 217 is the same handful of reads, made by hand over SSH: `/proc/loadavg` (15 to 25 on 16 CPUs on 2026-12-05), the tails of 36 run logs `/home/loop/loops/logs/run-CHANGE.log` for new `LOOP-EXIT N` lines (18 logs ended so: seven with 75, three each with 1, 10 and 12, one each with 0 and 20), the slot and seat lock files and whether their holder pids are alive, `git rev-parse main green` on the mirror (green moves only at `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green:89`) (green 28 hours and 1703 commits behind main that morning), and which live runs have written nothing for a long time. Each read is a separate command, each check-in rebuilds the "since last time" cursor in the transcript, and a missed read is a missed stall.

`automate-the-orchestrators-routine-found-on-1123` (approved) automates compile routing, resolver sessions, waits, disk, delegation and draft branches; it has no check-in. `coding-loop/FR-410` makes the orchestrator wait on hosts through blocking commands; it does not summarise a host.

The owner approved this draft in chat on 2026-12-05: "Accept everything. Launch it."

## What Changes

- **`coding-loop/FR-2037`: one command answers a check-in.** `mix lagrange.loop checkin [--since TIME] [--json]` prints, in one block: the host's load per CPU; each loop that ended since the last check-in (or `--since`) with its change and exit code, from the loop store; each held slot and heavy seat with its holder pid and whether that pid is alive; `main` and `green` of each loop repository's mirror with green's age and the commits main is ahead; and each live run with no event for 30 minutes, with the time of its last event. It stores its cursor in the person's state directory, so the next check-in shows only what is new. Read only: it starts, stops and frees nothing.

## Non-Goals

- Acting on what it finds (freeing seats, resuming runs, moving green); those stay with their own commands and changes.
- The alert items of `coding-loop/FR-1616` and `coding-loop/FR-1648`, which keep running every two minutes on the host.
- The live check line of `show-a-runs-phase-task-and-last-gate-line-live`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2037` (added).

## Metric

- Commands an orchestrator runs per check-in on a loop host, counted from the session transcript. Baseline: at least five on 2026-12-05 (load, run log tails, slot locks with pid checks, main and green, stalled runs). Target: 1. Falsified by a check-in that needs another read for one of the five figures.

## Impact

- New `packages/lagrange_loop/lib/lagrange/loop/checkin.ex` and its entry in `packages/lagrange_loop/lib/lagrange/loop/commands.ex`.
- New test `packages/lagrange_loop/test/lagrange/loop/checkin_test.exs`.

## Consumers

- The orchestrator skill's check-in routine.
