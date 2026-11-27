## Why

The owner asked on 2026-11-20 for a debt ledger (translated from Russian;
the repository holds English only): entries filled automatically by the
gates (a quarantined or skipped test, a host measurement split off, a
task an SCR deferred, a parked task, a slow test over its threshold, a pin
lagging behind main), manual only where no gate sees the debt; each entry
with what, where, origin, its cost in a metric, an expiry and the change
that closes it; a precommit check that refuses a new TODO, skip or
exclusion without an entry; a repository debt budget; an expired entry or
an overrun becomes a loop task with high priority. It reports and makes
tasks; it never blocks a landing beyond that precommit check.

On the base `d0d9980c1` debt is scattered and partly invisible:

- `Gatehouse.Bookkeeping.Debt` holds the rows of `debt: true` ratchet
  files to an owner and an end date (`testing/FR-929`, `FR-930`), and
  `schedule-the-debt-before-its-dates` warns before those dates. Nothing
  else is a ledger row.
- A quarantine tag has an owner and a date (`testing/FR-1084`); a skip
  tag, a TODO comment or an `exclude:` has neither and nothing counts it.
- An open task blocked on another change, a measurement task left open
  for a host, a parked loop task and a test file over its time budget
  (`testing/FR-1102`) each live in a different place with no cost and no
  end. The debt check (`packages/gatehouse/lib/gatehouse/bookkeeping/debt.ex:24`)
  reads only the `debt: true` ratchet files.

## What Changes

- **One ledger, filled by what the gates already read**
  (`testing/FR-1439`). `Gatehouse.OpenSpec.Debt.entries/2` collects each
  entry from its source: quarantine tags, annotated skip tags, TODO
  comments and exclusions, debt ratchet rows, open tasks with a
  `Blocked:` line, open measurement tasks, parked loop tasks from the
  journal, test files over the slow threshold in `time.ceiling`, and pins
  behind their upstream. Each entry has what, where, origin, cost as a
  metric and a value, expiry and closing change. Manual rows come from
  `debt: [ledger:]` only for what no source sees; a manual row that a
  source also sees is named as a duplicate.
- **A new marker needs its entry** (`testing/FR-1440`). The precommit
  step `debt_markers` refuses a line the work adds with a TODO, FIXME or
  XXX comment, a skip tag or an ExUnit exclusion unless it carries a
  `debt: CLOSING YYYY-MM-DD` annotation on its line or the line above,
  naming an open change or a handle and a future date.
- **A budget, a trend and due work** (`testing/FR-1441`). `mix
  gatehouse.debt` prints the entries, their cost by metric, the budget
  (`debt: [budget:]`) and the trend over 28 days from one `debt_total`
  journal event per day. `mix gatehouse.debt due --write` writes one
  draft change with `priority: 0` holding a task per expired entry and,
  over the budget, the costliest entries until the ledger fits. Exit 0
  in every case.

## Non-Goals

- Rescheduling or paying the existing ratchet rows:
  `schedule-the-debt-before-its-dates`.
- Changing quarantine rules (`testing/FR-1084`) or the time ceilings
  (`testing/FR-1102`); the ledger reads them.
- Blocking a landing on debt. Only `debt_markers` refuses, and only a
  marker the work adds.
- Running the due writer daily: the steward does that in
  `print-the-delivery-vitals-and-alert-on-thresholds`.
- Approving the due draft: it follows the repository's rule for drafts.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: the debt ledger, the marker check, the budget and the due
  draft.

## Impact

- `gatehouse`: `Gatehouse.DebtMarkers` (a `Gatehouse.Check`) and its
  annotation parser `Gatehouse.DebtMarkers.Annotation`.
- `gatehouse_openspec`: `Gatehouse.OpenSpec.Debt`, its sources, `mix
  gatehouse.debt` and the due draft writer.
- Lagrange's `Ops.Gates` adds `debt_markers` to precommit and
  `.gatehouse.exs` gains a `debt:` section.
- Reads the `park` events and the open stops of
  `keep-one-journal-and-one-cause-vocabulary` for the parked origin.
