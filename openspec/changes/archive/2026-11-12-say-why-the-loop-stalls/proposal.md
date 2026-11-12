## Why

On 2026-11-11 both server loops sat idle for hours, and nobody saw it
until the orchestrator read the journal by hand:

- (a) Every waiting change waited on changes that were finished but not
  archived. The watch's `wait:` items said only "waiting on X".
- (b) The loop's base `main` did not follow pushes to its mirror.
- (c) `main` had been red on the host since 2026-11-09, so `green` did
  not move and the loop ran old code. `status` prints the red main
  (`coding-loop/FR-238`), but only to a person who runs it.
- (d) The unit of one change failed. The change stayed claimed and
  silently stuck.

The person wants the loops to run unattended, measured as zero manual
interventions over 24 hours. Today the loop has no way to say it cannot
move. The idle digest (`coding-loop/FR-025`) is sent once per base
commit, and only when no loop is live. So a base that never moves gives
one digest and then silence, and a dead loop the watch still counts as
live suppresses the digest for good. Nothing is notified by default
either: `on_wait` (`coding-loop/FR-010`) is the only channel, and it is
unset.

## What Changes

- **A waiting reason names its root cause** (`coding-loop/FR-271`). The
  `wait:` item of each waiting change says "waits on X, which has no open
  task and is not archived", "waits on X, a draft", "waits on X, which
  waits on Y", "held: ...", or "claimed by loop L, whose unit U is
  failed". A change whose code loop ended failed or stalled, which the
  watch never starts again, now gets an item. Today it drops out of the
  list.
- **Idle with work opens one stall item** (`coding-loop/FR-272`). For
  `health: [stall_minutes:]` (default 30) nothing has started or been
  planned, no live loop is confirmed alive, and changes wait. The watch
  then opens one `stall` item for the orchestrator that lists each
  waiting change with its cause and the red base, if any. It calls
  `on_wait` once and prints one `warning:` line to the journal. The item
  is not repeated on later ticks. It closes when a loop starts or
  nothing waits.
- **A failed loop unit is released, retried once, then parked**
  (`coding-loop/FR-273`). A unit that ended without its loop recording
  `loop_ended` gets an `orphaned` event with the unit's result and the
  last `health: [tail_lines:]` lines of its journal. The claim is
  released. The change starts again from its branch up to
  `health: [unit_retries:]` times (default 1). After that it gets one
  item for the orchestrator with the tail, plus an `on_wait` call.
- **A red base past a threshold opens an item** (`coding-loop/FR-274`).
  The watch records `base_red` when it first sees the mirror's red
  marker (`coding-loop/FR-238`) and `base_green` when the marker clears.
  Once the base has been red longer than `health: [red_minutes:]`
  (default 120), it opens one item for the orchestrator that names the
  sha, the time it turned red and the log. The item closes when the
  base is green again.
- **`mix lagrange.loop metrics [--days N] [--json]`**
  (`coding-loop/FR-275`) prints, per day, the hours idle with work, the
  hours of red base, the failed units, the parked changes and the manual
  interventions. Each command that acts on the loop by hand (`answer`,
  `release --force`, `pause`, `resume`, a `run` outside the watch) records one
  `intervention` event.

## Non-Goals

- Fixing any cause. Archiving finished changes is the job of the
  `loop-autoarchive` lane. Making the base follow its upstream is the
  `loop-follow-base` lane's job. Making `main` green is a landing's job.
  This change detects and reports.
- A new notification channel or dependency. `on_wait` is the loop's
  channel. Pointing it at the host's `<product>-alert send` belongs in
  the loop host's configuration, not in this package.
- Changing the start rule, the lock rules or the digest of
  `coding-loop/FR-025`.
- A dashboard, a time series store, or alert routing by severity.

## Assumptions

- The claim of (d) stayed because the watch kept counting the loop live:
  `alive?/2` in `watch.ex` reads a unit as alive whenever `systemctl`
  exits non-zero. The host was not inspected from this lane (no ssh), so
  this is the likeliest path, not a confirmed one. FR-272 and FR-273
  cover the other paths too: a unit that is gone or failed, and a loop
  that ended failed and is never restarted.
- "Red base" means the mirror's `lagrange-green-failed` marker, as
  `Lagrange.Loop.Status.red_main/1` reads it today. A checkout with no
  marker never reports a red base.
- The stall threshold is a duration, not a tick count. A duration means
  the same thing whatever `interval:` is set to, and it survives a watch
  restart without new per-tick state.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-271` to `coding-loop/FR-275`.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Watch` (root causes, stall,
  unit failure, red base), `Lagrange.Loop.Inbox` (health items and their
  one notification), `Lagrange.Loop.Config` (`health:`),
  `Lagrange.Loop.Status` (the metrics), and `Mix.Tasks.Lagrange.Loop`
  (`metrics`, the `intervention` events).
- No migration: health items are `Item` rows with `inserted_at` and
  `closed_at`, and the transitions are `Event` rows.

## Consumers

- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: `watch` runs the
  checks on each tick, and `metrics` prints the figures.
- The loop host's watch units, through each product's `.gatehouse.exs`
  `loop: [on_wait:, health:]`.

Cost: a few rows per stall, failure or red period. Two `systemctl` or
`journalctl` reads per dead unit.
Escape hatch: set `health: [stall_minutes: nil, red_minutes: nil]` to
turn the items off. The root causes and the events stay.
