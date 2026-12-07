## Context

A lane cannot reach production; the loop host can, through
`LagrangeHost.Inventory` and `mix host.*`. The owner's rule: read-only,
never with secrets in hand.

## Decisions

### D1 The definition is code a reader can run

`openspec/live-checks/<name>.exs` evaluates to
`%{sql: "...", pass: [{"column", :op, value}], note: "what a pass proves"}`.
One statement; the check refuses more.

### D2 Read-only by the host, not by trust

`mix host.query` runs `psql` on the host with `default_transaction_read_only`
on, as the product's database role there. The loop host sends the text only;
no password, URL or key crosses.

### D3 Record beside the change

`live-checks.tsv` in the change folder: task, time, commit, status
(`pass`, `fail`, `unreachable`), row. The inbox item points at it.

### D4 Item keys

`live-check:<change>:<task>`: one open item per task, replaced when the
status changes.

## Enforcement

`mix openspec.check` (marker and definition), the job's tests.

## Risks / Trade-offs

A pass that proves less than the task asks is ticked by a person from the item; the job never ticks. The query's author can write a weak rule.

## Forward review

### Related changes

`mix gatehouse.openspec.related` hits: `catch-dependency-drift-on-main-each-night` (the nightly tick and item pattern reused, not edited).

### Options

Two-way door: a marker, a job and an item; deleting the job leaves tasks as they were.

### Load and time budget

One read-only query per named task per night over ssh; a query that takes longer than a set bound is cut and recorded `fail`. Baseline not yet measured.

### Complexity

O(named tasks) per tick.

### Resource bounds

One ssh and one `psql` per check, sequential; each bounded by a timeout; a crash leaves no state but a missing tsv line.

### Recursion and re-entry

The job's own item and tsv are not tasks; it reads nothing it writes.

### Failure and degraded mode

A host that cannot be reached records `unreachable`, opens no pass or fail item and retries; tasks stay open as today.

### Security and tenancy

Read-only transaction on the host, host-side credentials only, no secret in the query or the loop host; production data in a result row is shown only in the inbox of the operator.

### Public interface

`Live-check:` marker, `openspec/live-checks/<name>.exs`, `mix host.query`, `mix lagrange.loop live_checks`: all new.

### Observability

`live-checks.tsv` lines and the age of the oldest open `live-check:` item.

### Second and third step

Other markers (a log search, a metric read) can follow the same shape; at 10x checks the sequential run needs a bound per tick.
