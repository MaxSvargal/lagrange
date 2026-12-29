## Forward review

### Related changes

- `steward-the-loop-host-by-a-written-policy` names the steward's own work; the reviews were not in its policy.
- `keep-the-inbox-to-decisions` folds asks, not review items.

### Options

Two-way door: the account of two units and the place of their log. Signing the steward in as an agent would add an account to hold and renew.

### Load and time budget

One session a day and one a week, as planned before; they produced nothing since 2026-12-14.

### Complexity

One account name in the units and one error kept.

### Resource bounds

The logs and reports live under `_loop/reviews` and follow the retention of the loop directory.

### Recursion and re-entry

n/a: a review starts no review.

### Failure and degraded mode

A session that fails leaves one item with its error; the next run replaces it.

### Security and tenancy

The units get the rights the loops already have and no more; the steward gains none. The log is readable by the owner's group.

### Public interface

No new command or setting.

### Observability

The item's reason and the health unit's line name the error and the log.

### Second and third step

The figures of the weekly report once the daily one is read for a week.
