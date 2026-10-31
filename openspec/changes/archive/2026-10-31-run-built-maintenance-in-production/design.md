## Decisions

### D1 — the event count travels as run metadata

`RunArchive.compact/2` already holds the events it archived, and product code and tests match `{:ok, run}`. It sets `:events_archived` metadata on the returned run, so no public shape changes and no second query runs. Rejected: a count query per run in the worker, and a new return shape.

### D2 — `outstanding` is counted after the reclaim

The line reports the ledger as the pass leaves it. The test compares the line with a ledger count taken after the pass, not a fixed number: the shared test cluster holds other stores, each sighted in this database's ledger.
