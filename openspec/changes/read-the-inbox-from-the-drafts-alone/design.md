## Forward review

### Related changes

- `keep-the-inbox-to-decisions` sets what the inbox prints; this change sets what it reads.
- `close-every-ask-its-run-can-no-longer-take` SCR-001 proposes the same split of reading and withdrawing for `coding-loop/FR-738`.
- `run-the-loop-cli-from-a-build-a-landing-swaps` covers the start of `mix`.

### Options

Two-way door: one commit takes it back. Caching the whole roadmap instead would keep the forced checkout and the writes of a reading command.

### Load and time budget

Over 100 s today, under 5 s after its start as the target. The tick does the same work as before.

### Complexity

One reading less in each of two commands; the scan loses an argument.

### Resource bounds

The scan's cache is kept by content, in the store that already holds the other scans, under its retention.

### Recursion and re-entry

n/a: the command starts nothing.

### Failure and degraded mode

With the watch stopped a stale ask stays listed until its next tick; nothing is lost.

### Security and tenancy

The command reads the rows it read before and writes none.

### Public interface

`ScenarioLinks.definitions` loses its cache argument; its callers are in the two packages named under Impact.

### Observability

The metric is the time of the command, read on the loop host (task 2.1).

### Second and third step

The same reading serves `status`, then `brief` when its cost is measured.
