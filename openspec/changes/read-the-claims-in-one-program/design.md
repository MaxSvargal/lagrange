## Forward review

### Related changes

- `batch-the-loops-verbs-and-its-tick` pushes the refreshes at once (`coding-loop/FR-12410`); this one lets most ticks push none.
- `read-a-ticks-history-once` cut the reads of the history; its 3.1 measures the live tick after both.

### Options

1. One `git cat-file --batch` over the listed objects: chosen, as `Gatehouse.ShebangMode` reads its blobs.
2. A cache of the claims by object: refused, one more state for what one program answers in 0.03 s.

### Load and time budget

Three programs a read: the listing, the fetch and the batch.

### Resource bounds

The list of objects is a temporary file, removed after the read. The batch has the 10 seconds of every git call there.

### Recursion and re-entry

n/a: a read, and a push under the leases of `coding-loop/FR-12410`.

### Failure and degraded mode

A batch that fails or does not parse is read claim by claim as before. A watch that restarts keeps its claims: they are refreshed under its new pid before the hour ends.

### Security and tenancy

n/a: the same refs from the same remote.

### Public interface

None.

### Observability

The `start` time of a tick's log line.
