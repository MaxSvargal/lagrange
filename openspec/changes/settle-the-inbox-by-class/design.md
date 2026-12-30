## Forward review

### Related changes

- `keep-the-inbox-to-decisions` sets what is printed and folds asks of one shape.
- `batch-the-loops-verbs-and-its-tick` takes several named targets in one call; `--match` selects by class.

### Options

Two-way door: a settled row stays in the store with its answer and can be raised again by its cause. Deleting old rows would lose the record and is refused.

### Load and time budget

One grouped query per tick in place of one row per change; about 500 rows fewer to write.

### Complexity

A wider key, two wider filters and one bulk update; no new table.

### Resource bounds

Open rows fall from about 1500 to under 60; closed rows follow the store's retention.

### Recursion and re-entry

n/a: closing a row starts no turn; an ask is never answered by class.

### Failure and degraded mode

A row closed too early opens again at the next tick, for its condition still holds.

### Security and tenancy

Rows for the person are left out of `--match` by an orchestrator, as `decide` refuses them by id today.

### Public interface

`decide` gets `--match`, `--dry-run` and `--apply`.

### Observability

`--dry-run` prints the count per class; `status` prints the count per cause.

### Second and third step

Policy rows of the steward can name the same classes.
