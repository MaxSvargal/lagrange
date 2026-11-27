## Context

`testing/FR-1103` refuses, at a hand-back in enforcing mode, a test file
the diff selects whose median runs past its `time.ceiling` row by a
fifth, after one rerun alone; outside a hand-back it reports every file
over budget (`packages/gatehouse/lib/gatehouse/tests/time_budget.ex:63`
to `:100`). The medians are the store's last samples of each file
(`packages/gatehouse/lib/gatehouse/tests/store.ex:122`).

## Evidence

Prepush rows, gate host 178, 2026-11-26:

| train | `time_budget` | seconds | files reported |
|---|---|---|---|
| train38-1126 | warned | 36.9 | 720 |
| train39-1126 | warned | 24.1 | 721 |

Both name the same first file with the same median (2845 ms against
2000 ms), so the list does not move from train to train. The samples
come from suite lanes of the same prepush: train38's `affected` ran at
"CPU over wall 14.9 cores" with "most items at once 23"; 25 of its 38
items missed their prediction by more than a factor of 2. Train39's
`affected` ended `ENVIRONMENT (overload)`.

## Decisions

**D1. Filter, do not scale.** A sample at a factor of 1.5 or less is
judged as it is; one above is kept for the predictions of the planner
and never judged. Alternative: divide by the factor. Rejected: two runs
at the same load differ by more than the budget's margin.

**D2. Unknown is not low.** Old samples have no factor; counting them
as low keeps today's 720 rows until they age out.

**D3. One line for the unjudged.** The count of files without a low
sample is printed once, so a run on a loaded host says why it judged
little.

## Risks

- A host that is always loaded judges no file: the summary line names
  that count, and the hand-back rerun alone (`testing/FR-1103`) still
  runs at its own load.
