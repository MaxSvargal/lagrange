## Why

The owner asked on 2026-11-20 for a small fixed set of metrics computed
from the journal (translated from Russian; the repository holds English
only): flow (approve-to-main lead time, landings per day, the count and
age of near-done changes), quality (red-main time, time to green), loops
(commits per hour per loop, coder turns with no edit, park share), gates
(minutes p50 and p95, share not green, flakes, overload reds), host (load
per core, heavy-run queue wait) and debt (entries, cost, trend). A `mix`
task prints them; the steward writes one daily line; a push alert goes
out only on thresholds: a loop with 0 commits in 2 hours, load over twice
the cores, red main over an hour, more than 5 near-done changes.

On the base `d0d9980c1` the figures exist in pieces and none of them is a
daily line or an alert:

- `mix gatehouse.metrics` (`verification/FR-1134`) is a weekly report of
  cost, lead time per lane, first pass, escaped defects and waits, with
  targets; it has no near-done count, no red-main time, no loop or host
  figures and no thresholds.
- `mix lagrange.loop metrics` (`coding-loop/FR-275`, `FR-369`) prints a
  loop's health per day from its own database: the journal does not feed
  it and it raises nothing.
- The only push alert is the idle-red alarm (`coding-loop/FR-356`): a
  red verdict while nothing works on it. A loop that stops landing, a
  host at three times its cores and a pile of nearly finished changes
  raise nothing. The weekly report (`packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics.ex:43`)
  holds no daily line and no threshold.

## What Changes

- **A fixed set of figures** (`verification/FR-1378`). `mix
  gatehouse.vitals` computes the six groups from the journal, the base's
  first-parent history and the changes, over `--days N` (1 by default),
  and prints them, or one line with `--line`, or JSON with `--json`. A
  figure whose input is absent prints `n/a` naming the missing event
  kind.
- **Four thresholds** (`verification/FR-1379`). `Gatehouse.OpenSpec.Vitals.alerts/2`
  names each breach: a loop with work and no landed task in 2 hours, a
  load per core over 2, red main for more than 60 minutes, more than 5
  near-done changes. The values are `.gatehouse.exs` `vitals: [alerts:]`
  with these defaults. `mix gatehouse.vitals --alerts` prints them and
  exits 0.
- **The steward writes the day and raises only breaches**
  (`coding-loop/FR-648`). Each steward pass appends a `host_load` sample;
  the first pass of a UTC day appends one `vitals` event and one line to
  the steward's vitals log, and runs the debt due writer of
  `keep-a-debt-ledger-the-gates-fill`; a breach sends one push alert
  through the host's alert channel when it starts and one when it
  clears, and nothing in between. The loop's turn events gain the edit
  count the no-edit share needs.

## Non-Goals

- Replacing `mix gatehouse.metrics` or its weekly targets; it stays the
  weekly report.
- Replacing the idle-red alarm; red main over an hour is a second,
  coarser alert.
- Dashboards: the console's pages read the same journal
  (`watch-the-platform-from-a-console-app`).
- Tuning thresholds per loop or per host; one repository setting.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: the vitals figures and thresholds.
- `coding-loop`: the steward's daily line, host samples and breach
  alerts.

## Impact

- `gatehouse_openspec`: `Gatehouse.OpenSpec.Vitals` and `mix
  gatehouse.vitals`.
- `lagrange_loop`: `Lagrange.Loop.Steward.Vitals`, called by the
  steward pass; the runner's `loop_turn` figures gain `edits`.
- Reads the `park` and `host_verdict` events and the cause classes of
  `keep-one-journal-and-one-cause-vocabulary`.
