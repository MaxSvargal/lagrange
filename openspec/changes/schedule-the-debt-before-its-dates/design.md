## Context

`give-every-ratchet-an-owner-and-an-end` gave every debt row an owner and
an end date, and `Gatehouse.Bookkeeping.Debt` fails a row once its date
has passed (`testing/FR-929`). The dates were set when the rows were
annotated, so they sit within one 17-day window: 1374 rows between
2027-01-18 and 2027-02-03, 424 of them on 2027-01-26 (counted on `main`
2026-11-05, by `owner:`/`until:` note). This change makes the cliff
visible before it arrives and spreads the work across the weeks left.

## Decisions

### D1. This change owns the rescheduled rows

The rescheduled unlinked-scenario and compile-connected rows read
`# owner: schedule-the-debt-before-its-dates until: <batch date>`. A
change as owner is what `testing/FR-929` already accepts (the boundary
opt-outs name `declare-the-public-surface-in-one-place`), and it points
a lane at the task that pays the row. The person stays accountable as
the change's approver. Alternative: keep `@maxsvargal` on every row
(rejected: the gate then names a person for every row in every batch,
and the batch's task is one more lookup away).

### D2. Eight weekly batches, none over the cliff limit

Batches end on working days from 2026-11-23 to 2027-01-13, grouped by
capability for unlinked scenarios and by package for compile-connected
edges, so one lane reads one spec or one package per batch:

| Batch | Date | Rows |
|---|---|---|
| B1 | 2026-11-23 | unlinked `testing` 174 |
| B2 | 2026-11-30 | unlinked `accounts` 123, `tenancy` 43 = 166 |
| B3 | 2026-12-07 | unlinked `verification` 108, `observability` 12, `sandbox` 3, `webhooks` 1; compile `lagrange_kernel` 46, `lagrange_storage` 6, `lagrange_model_access` 3, `lagrange_billing` 2 = 181 |
| B4 | 2026-12-14 | unlinked `model-access` 107, `metering` 51, `billing` 22 = 180 |
| B5 | 2026-12-21 | unlinked `platform` 106, `web-shell` 15, `assets` 39 = 160 |
| B6 | 2027-01-04 | compile `lagrange_web_kit` 38, `lagrange_admin_kit` 84; unlinked `operators` 43 = 165 |
| B7 | 2027-01-08 | unlinked `engine` 81, `admin-console` 55 = 136 |
| B8 | 2027-01-13 | compile `lagrange_engine` 99, `lagrange_hosting` 19, `lagrange_resource` 13; unlinked `deployment` 63 = 194 |

The 18 boundary opt-outs keep `declare-the-public-surface-in-one-place`
as owner and move to 2027-01-15. That change's tasks 1.3 and 3.2 pay
them. The week of 2026-12-28 holds no batch. The compile engine rows come last because
`pay-down-the-ratchet-rows` task 3.3 waits for
`split-the-flow-runtime-from-agent-words` to archive. Alternative: one
date per file (rejected: 1046 rows on one date is the cliff again).

### D3. Forced edges leave the schedule first

Before B3, every compile-connected row that an Ash or Spark DSL section
forces becomes a standing row, `# owner: <o> forced: <section>`, under
`testing/FR-1049` of `close-the-ratchet-and-surface-follow-ups`, which
this change depends on. Such a row is no debt, so it needs no date. Batch
sizes shrink by what moves. Alternative: date them too (rejected: a date
on an edge the DSL requires is a promise nobody can keep).

### D4. A missed batch moves one week, onto a date under the limit

When a batch is not paid by its date, its remaining rows move in a
commit to the next week whose date holds fewer than `cliff` rows,
naming the batch and the reason in the commit body. A row is never moved
past 2027-01-15, the last date of the schedule. A batch that cannot fit
before then goes to the person as a question. Alternative: move the
whole schedule (rejected: that rebuilds the cliff).

### D5. Paying a row

- **An unlinked scenario** is paid by a test tagged with its id, or by
  an SCR from `openspec/templates/scr.md` that restates or removes it,
  since specs are read-only to a lane. Its row leaves through the
  baseline's own write, which only lowers.
- **A compile-connected edge** is paid by cutting it, as
  `pay-down-the-ratchet-rows` design D4 does, or by D3.

### D6. Both limits are code defaults

`warn_days: 30` and `cliff: 200` join the `bookkeeping:` defaults in
`Gatehouse.Bookkeeping`, so `.gatehouse.exs` (read-only to lanes) is not
edited. With weekly batches, 30 days means each batch is reported for
about four weeks before it can fail, which leaves room for an SCR round
with the person. 200 is just above the largest batch (194). Alternative:
`cliff:` as a share of all rows (rejected: the work a lane can do in a
day does not scale with the size of the file).

### D7. Both findings are reports

Neither finding fails the gate (`testing/FR-059`): each groups rows into
one line, so a lane sees one finding per batch, not 174. The step ends
`warned`, which `mix precommit` already prints in its summary.

## Risks / Trade-offs

- [The first batch is warned on the day this change lands] -> B1 is 18
  days out from the draft; the warning is the point.
- [Rescheduling by hand miscounts] -> task 1.3 checks the per-date
  counts with the new cliff report, whose oracle is D2's table.
