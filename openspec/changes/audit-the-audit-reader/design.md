## Decisions

- **D1. The guard already sees every page.** `ScreenGuard` records a show
  page; it records the log's index and show pages too, with the tenant left
  nil, through `Lagrange.Operators.Audit.record_read/3`.
- **D2. `operators/FR-020` is modified, not doubled.** Its last sentence
  exempted the log; the exemption is removed, and a page of a record no
  tenant owns stays unrecorded.

### Enforcement

The scenarios below, and the append-only log itself.

### Reuse record

| Candidate | Verdict |
|---|---|
| `Lagrange.Operators.Audit.record_read/3` and its hourly identity | reused: no new table or action |
| `LagrangeAdminWeb.ScreenGuard` | reused: the hook every screen mounts |
