## Why

On 2026-11-19 the orchestrator found two stalls that had run for days
while `mix lagrange.loop status` said the loops were running. Observed by
the orchestrator from the loop events and the host, not a timed
measurement; task 3.1 records the figures as `MEASURED`.

- **RESHER coded and committed nothing.** Its loops made about 48 task
  starts and 0 task commits from 2026-11-15 on. Each coder turn edited
  files, and each task commit was refused by RESHER's commit-msg hook,
  which rejects Cyrillic subjects. The runner records a `task_started`
  event for each start
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1242`) and a
  `closed` event with the commit for each committed task
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2490`), so the gap
  was in the store all along. No rule reads it.
- **Twelve Lagrange loops waited a day for a warm slot.** They sat in
  `Lagrange.Loop.Slot.wait/3`
  (`packages/lagrange_loop/lib/lagrange/loop/slot.ex:121`) behind a pool
  of 4 slots, at load 8 on 16 cores. Each loop's unit was alive.

Every health rule the loop has reads activity, not output. The stall item
(`coding-loop/FR-272`) needs "no loop is live", so a host full of live
loops never raises it. The idle-red alarm skips a repository while a run
is in flight
(`packages/lagrange_loop/lib/lagrange/loop/idle_red_alarm.ex:45`). The
coding share of `keep-each-seat-full-of-coding-sessions`
(`coding-loop/FR-562`) counts minutes in which a coder ran, and RESHER's
coders ran all week. Neither stall produced an item, an `on_wait` call or
an alert.

## What Changes

- **No output while loops run opens one health item
  (`coding-loop/FR-578`).** Each tick, per repository the watch serves,
  the watch counts task commits (`closed` events that carry a commit) and
  coder turns with edits over the last
  `health: [output_minutes:]` (default 120). When at least one loop of
  the repository ran through the whole window and no task commit landed
  in it, the watch keeps one item of kind `no_output` for the
  orchestrator. It names each running loop with its change, its last
  event and that event's age, and the window's task starts and edited
  turns. Opening it runs `on_wait` once and writes one `warning:` line.
  The item closes at the next task commit or when no loop runs.
- **`status` prints output per repository (`coding-loop/FR-579`).** One
  `output:` line: task commits in the last hour and per hour over the
  window, coder turns with edits, task starts, and the age of the last
  task commit. `--json` carries the same figures.
- **The alert reaches the host's channel while loops run
  (`coding-loop/FR-580`).** The idle-red alarm sends an open `no_output`
  item through `LAGRANGE_REACT_ALERT` at once and then hourly, even while
  runs are in flight, which is the case it exists for.

## Non-Goals

- Finding the cause. The item names the last event of each loop; the
  orchestrator reads the log. RESHER's commit-msg hook and the slot pool
  have their own fixes (`size-the-warm-slot-pool-from-the-host`).
- Stopping or restarting loops. The item asks; nothing is killed.
- The idle host (`coding-loop/FR-272`, `notice-a-loop-host-idle-behind-asks`)
  and an item that waits unseen (`raise-an-unseen-item-past-its-age`).
  This rule covers the host that is busy and produces nothing.
- A weekly figure. `report-cost-speed-and-quality-each-week` owns the
  weekly report; this change gives a figure per tick and an item.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-578`, `coding-loop/FR-579` and
  `coding-loop/FR-580` (added).

## Metric

- Hours with running loops and no task commit before an item opened:
  about 96 on RESHER and about 24 on Lagrange in the week to 2026-11-19
  (observed; task 3.1 counts them as `MEASURED`). Target: at most
  `output_minutes` plus one tick.
- Task commits per hour per repository, printed by `status`; no target
  here, the baseline for the weekly report.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Watch` (the output check after the
  health checks), `Lagrange.Loop.Inbox` (`no_output` items through
  `alert/3`), `Lagrange.Loop.Config` (`health: [output_minutes:]`),
  `Lagrange.Loop.Status` (the `output:` line),
  `Lagrange.Loop.IdleRedAlarm` (the busy exception).
- No resource module and no host role. A deploy of the platform to the
  loop host applies it.
