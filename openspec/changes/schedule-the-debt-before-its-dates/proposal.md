## Why

`testing/FR-929` fails the gate once a debt row passes its end date. On
`main` (counted 2026-11-05), 1374 debt rows end within 17 days of each
other, and nothing warns before the first one fails:

| File | Rows | Owner | End dates |
|---|---|---|---|
| `ops/baselines/unlinked_scenarios.baseline` | 1046 | `@maxsvargal` | 2027-01-18 (12), 01-25 (157), 01-26 (424), 01-27 (109), 01-29 (174), 01-30 (170) |
| `ops/baselines/compile_connected.tsv` | 310 | `@maxsvargal` | 2027-01-27 (310) |
| `ops/baselines/boundary_opt_outs.tsv` | 18 | `declare-the-public-surface-in-one-place` | 2027-02-03 (18) |

On 2027-01-26 alone 424 rows end, and on 2027-01-27 another 419. A gate
that is green on 2027-01-17 turns red for every lane at once, and no
lane can pay 400 rows in the day it learns of them. The debt check
reports a row only after its date has passed, so the first sign of the
cliff is a failed gate.

## What Changes

- **The debt check warns ahead.** Each group of debt rows with one file,
  owner and end date that ends within 30 days is reported as one
  finding. The step ends `warned` and the gate passes.
- **The debt check reports a cliff.** An end date on which more than 200
  debt rows end, across all debt files, is reported as one finding. The
  step ends `warned` and the gate passes.
- **The rows are rescheduled into eight weekly batches**, from
  2026-11-23 to 2027-01-13, none over 200 rows, each owned by this change
  and paid in its own task. The 18 boundary opt-outs keep their owner and
  move to 2027-01-15. Each compile-connected edge that a DSL forces
  becomes a standing row under `testing/FR-1049` of
  `close-the-ratchet-and-surface-follow-ups` and leaves its batch.

## Non-Goals

- Making a near or crowded date fail the gate: both are measures, and
  `testing/FR-059` reports a measure and never fails on it. Only a row
  past its date fails, as now.
- Paying a row by raising another, or by moving a missed batch past the
  old cliff. A missed batch moves one week, onto a date under the cliff
  limit (design D4).
- Editing `.gatehouse.exs`: both limits are defaults in code, which a
  project may override under `bookkeeping:`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1070` and `testing/FR-1071`.

## Impact

- The app gatehouse, whose suite holds the tests of `testing/FR-1070`
  and `testing/FR-1071`: `Gatehouse.Bookkeeping.Debt` (the two new
  findings) and `Gatehouse.Bookkeeping` (the `warn_days:` and `cliff:`
  defaults).
- `ops/baselines/unlinked_scenarios.baseline`,
  `ops/baselines/compile_connected.tsv`,
  `ops/baselines/boundary_opt_outs.tsv`: each row's `owner:` and
  `until:` notes. No count rises.
- The tests and specs each batch links or restates, named in its task.

## Consumers

- Axonn, Reelsberry, RESHER: their own debt files get both reports with
  no configuration. Cost: a `warned` step 30 days before a row's date.
  Escape hatch: `bookkeeping: [warn_days: 0]` turns the early warning
  off, and a large `cliff:` value turns the cliff report off.
- The person who owns the rows: the schedule is theirs to approve, since
  each date is their commitment (`testing/FR-059`).
