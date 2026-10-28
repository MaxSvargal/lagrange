## Decisions

- **Generic in Bookkeeping, measure in the step.** Bookkeeping already
  parses every kind and knows its key (`bookkeeping.ex`, the kind table);
  only the step knows what holds today. The step passes its current
  findings as keys; Bookkeeping compares.
- **Fail, not report.** A stale row costs one `--write` to fix and nothing
  to the product; leaving it lets a new violation in unseen.

## Edge cases

| case | handling |
|---|---|
| a row's subject renamed | stale under the old key; the new key is a new violation, fixed or baselined explicitly |
| a step that cannot measure (a package failed to compile) | the step's own failure stands; no row is judged stale |
| a `:register` or `:ledger` kind (rows only join) | not judged; these record history, not violations |
| merge-driver conflict | the `bookkeeping` merge driver keeps both sides; the next run reports the stale side |

## Enforcement

Tests keyed `testing/FR-303/S1`-`S4`.
