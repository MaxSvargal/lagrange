## Context

The runner writes one `task_started` event per task start
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1242`), one `turn`
event per agent turn with an `edited` figure
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2158`) and one
`closed` event with the task commit's sha
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2490`). Every event
carries its loop and change, and every loop its repository root. The watch
already runs health checks per tick under `health:`
(`packages/lagrange_loop/lib/lagrange/loop/config.ex:104`) and opens
keyed items through `Lagrange.Loop.Inbox.alert/3`
(`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:50`), which runs
`on_wait` once per new key. The idle-red alarm sends open orchestrator
items to `LAGRANGE_REACT_ALERT`, but only while nothing runs
(`packages/lagrange_loop/lib/lagrange/loop/idle_red_alarm.ex:45`).

## Goals / Non-Goals

**Goals:** an alarm that reads what the loops produce, not whether they
are alive; one item per repository, through the paths the loop already
has; a figure in `status` a person can read at a glance.

**Non-Goals:** diagnosing the cause, acting on the loops, weekly figures.

## Decisions

- **D1. Output is a task commit.** The signal is a `closed` event whose
  `commit` is set, in the repository's loops. A coder turn with
  `edited > 0` is printed beside it, because "edits and no commits"
  (RESHER) and "no edits and no commits" (the slot wait) point at
  different causes, but it does not clear the alarm. *Alternative:*
  count landed changes. Rejected: a change lands after many tasks, so the
  window would have to be a day or more.
- **D2. The window needs a loop that ran through all of it.** The item
  opens when some loop of the repository started before
  `now - output_minutes` and has not ended, and no task commit of the
  repository is inside the window. A loop started 10 minutes ago never
  counts, so a fresh start never alarms. *Alternative:* any running loop
  with no commit of its own. Rejected: one slow loop among ten busy ones
  is normal; the alarm is per repository.
- **D3. One item per repository, keyed `no_output:<repository>`.** Kind
  `no_output`, addressee orchestrator, opened with `Inbox.alert/3`, so
  `on_wait` runs once per key. Its reason lists up to 12 loops by change
  with their last event kind and age (for example `loop 1a2b3c4d
  (add-x): last event slot_wait 22 h ago`), then a count of the rest, and
  the window's task starts and edited turns. A later tick updates the
  evidence and does not open a second item. The first tick with a task
  commit in the window, or with no running loop, closes it.
- **D4. The host channel hears it while runs are in flight.** The
  idle-red alarm treats an open `no_output` item as standing whether or
  not the repository is busy, sends it at once and then every hour while
  it stays open, with the same state file and retry as today. Other items
  keep the idle rule.
- **D5. `status` prints the figure.** One `output:` line per repository:
  `output: 0 task commits in 1 h, 0.0/h over 120 min; 14 edited turns,
  48 task starts; last task commit 4 d ago`. The figures come from one
  count query over the events of the window.

## Risks / Trade-offs

- [A long task with no commit for two hours alarms] -> the window is a
  setting; a repository whose tasks are long sets `output_minutes`
  higher. Today's task estimates are 15 000 to 80 000 tokens, minutes
  of work each.
- [A quiet night with one long-running loop alarms] -> the item is
  for the orchestrator, closes on the next commit, and costs one line.
- [The count query grows with the store] -> it reads events of one
  window by the indexed time and kind.

## Migration Plan

The check starts at the first tick after the deploy, over events already
in the store, so a repository stalled at deploy time gets its item at
once. Rollback: `health: [output_minutes: nil]` turns the check off.

## Open Questions

- Default window 2 h, or 1 h? Recommended: 2 h, as the lesson states;
  tasks of 80 000 tokens can run an hour, and the item's cost is low, so
  a person can lower it per repository.

## Reuse record

- `Lagrange.Loop.Inbox.alert/3` and keyed items, as the stall item of
  `coding-loop/FR-272` uses them.
- The `closed`, `turn` and `task_started` events the runner writes; no
  new event.
- `Lagrange.Loop.IdleRedAlarm` and its state file, sender and retries for
  the host channel.
- The `health:` section of `Lagrange.Loop.Config`.
- Considered and not used: the coding share of `coding-loop/FR-562`
  (`keep-each-seat-full-of-coding-sessions`), which counts minutes a coder
  ran and would read RESHER's week as fully used; the weekly report of
  `report-cost-speed-and-quality-each-week`, which is too slow for an
  alarm.

## Forward review

### Related changes

- `say-why-the-loop-stalls` (archived; `coding-loop/FR-272`): the stall
  item for a host with no live loop. This change takes the case it
  leaves.
- `keep-each-seat-full-of-coding-sessions` (approved): its coding share
  is a time figure; this change adds the output figure. No edit needed.
- `raise-an-unseen-item-past-its-age` (draft, `lane/reliability-drafts`):
  when it lands, a health item is raised at once and repeated by its
  rule; D4 then overlaps with it and the later of the two to land drops
  the duplicate send.
- `size-the-warm-slot-pool-from-the-host` (draft, this lane): fixes the
  slot-wait cause found on 2026-11-19.

### Options

Two-way door: one setting, one item kind, one status line, one branch in
the alarm. `output_minutes: nil` returns today's behaviour.

### Load and time budget

One count query per repository per tick over a 2 h window of events;
on 2026-11-19 a few hundred rows. No new process.

### Complexity

O(events in the window) per tick.

### Resource bounds

At most one open item per repository; the reason lists at most 12 loops.

### Recursion and re-entry

None. A tick reads and writes one item.

### Failure and degraded mode

If the count query fails, the tick writes one `warning:` line and opens
nothing; the next tick tries again.

### Security and tenancy

The item names changes and loop ids of its own repository only; a
repository's figures are never shown in another's status.

### Public interface

Setting `health: [output_minutes:]`, item kind `no_output`, the
`output:` status line and its JSON keys. Compatible additions.

### Observability

The item, the `warning:` line and the `output:` figures in `status`.

### Second and third step

The weekly report can read the same figure per day; a steward policy
entry can act on a `no_output` item once its causes are classed.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1018,1805,2041`,
`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:50`,
`packages/lagrange_loop/lib/lagrange/loop/idle_red_alarm.ex:45`,
`packages/lagrange_loop/lib/lagrange/loop/slot.ex:121`.
