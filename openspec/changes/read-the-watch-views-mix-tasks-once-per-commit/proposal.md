## Why

MEASURED 2026-11-14 on the loop host (16 cores, load average 116 to 132), from
a `ps` snapshot:

- The RESHER `mix lagrange.loop watch` (one process) had used 2:01 CPU-hours
  in 2.9 hours of wall time: 69% of a core, about 16 core-hours a day.
- The Lagrange watch used 13.6% of a core, about 3 core-hours a day.
- A `git grep --untracked ... defmodule Mix.Tasks` child of the Lagrange
  watch was seen in two snapshots in a row (two different pids).
- 18 `mix lagrange.loop run` processes were waiting at the time.

From the code at `0d7a4bad5`: each tick checks the base out into the watch's
view and calls `Lagrange.Loop.Inbox.withdraw/2` (`coding-loop/FR-248`). That
calls `Lagrange.Loop.Tasks.pick/2` once per waiting run, and each pick calls
`Gatehouse.OpenSpec.Ready.tasks/3`, which reads the Mix tasks the tree defines
(`verification/FR-1178`) with two `git grep --untracked` over the whole tree,
one over `*.ex` and one over `*mix.exs`. A tick with N waiting runs starts 2N
tree-wide greps, and the next tick on the same base commit starts them all
again. The view is a function of its commit: the watch checks it out with
`--force` and runs `clean -fdx` before each read.

The snapshot does not say how much of the 69% the greps are. This change
first makes each tick say where its time goes, then removes the repeat.

## What Changes

- **The watch reads its view's Mix tasks once per commit**
  (`coding-loop/FR-417`). One reading serves every waiting run of a tick and
  every later tick on the same commit; a new commit is read again. A picker
  on a lane worktree reads its tree as before.
- **Each tick reports where its time went** (`coding-loop/FR-418`): the
  summary line names the tick's wall time and the time of each phase.

## Non-Goals

- Changing the watch interval (`loop: [interval:]`, default 60 s). That is
  the owner's call; see design.md, Open question.
- Skipping the view's `checkout --force` and `clean -fdx` on an unmoved
  commit, or waking the watch on a ref change instead of a timer. Both wait
  for the figures `coding-loop/FR-418` gives.
- Changing what `verification/FR-1178` counts as a defined Mix task.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-417` (the per-commit reading) and
  `coding-loop/FR-418` (the tick's phase times).

## Consumers

- Lagrange: `packages/lagrange_loop` (`Lagrange.Loop.Watch`,
  `Lagrange.Loop.Inbox`, `Lagrange.Loop.Tasks`) and
  `packages/gatehouse_openspec` (`Gatehouse.OpenSpec.Ready` takes the set as
  an option).
- Axonn, Reelsberry, RESHER: no edit; their watches run the Lagrange code.

Cost: none for a consumer.
Escape hatch: none needed; with no reading for the commit, the watch reads
the tree as it does today.

## Impact

`packages/lagrange_loop` and `packages/gatehouse_openspec`. Builds on
`check-a-change-is-ready-before-its-first-turn` (approved; its `Ready` module
is on the base).

## Metric

CPU share of each `mix lagrange.loop watch` process over one hour (CPU
seconds over wall seconds, from `/proc/<pid>/stat`), interval unchanged:

- RESHER watch: target at most 20% of a core, from 69% on 2026-11-14.
- Lagrange watch: target at most 5%, from 13.6% on 2026-11-14.

`git grep` processes the watch starts per tick on an unmoved base: target 0,
from 2 per waiting run (read from the code, not counted on the host).
