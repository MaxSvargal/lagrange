## 1. Reports and the schedule

- [x] 1.1 Write `testing/FR-1070/S1` to `S3` first in `packages/gatehouse/test/gatehouse/bookkeeping_debt_test.exs` through `Gatehouse.Bookkeeping.Debt.findings/2` with a fixed `today`, then add the `warn_days:` default (30) to `Gatehouse.Bookkeeping` and the grouped non-blocking finding to `Gatehouse.Bookkeeping.Debt` by design D6 and D7. Verify S1 to S3 and the existing debt tests. Oracle: one finding per row instead of per group gives S1 fifteen findings, not two; comparing with `Date.before?/2` against `today + warn_days` without counting days reports S2's row at 31 days.
  Fault-injection: packages/gatehouse/lib/gatehouse/endings.ex -- groups/2 made one group per row instead of per file, owner and date
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping_debt_test.exs:125 -- "each group of rows within 30 days"
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping/debt.ex -- the window ran to warn_days + 1, so a row 31 days out was reported
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping_debt_test.exs:142 -- "rows 31 days out are not reported"
  Fault runs 2026-12-13 (`lagrange-lane-run lagrange files:packages/gatehouse/test/gatehouse/bookkeeping_debt_test.exs`): one group per row 9/10, the window one day wide 9/10; red on the base, S1 and S3 failing (S2 holds on the base: nothing reported), green 10/10.
  The groups come from `Gatehouse.Endings.groups/2` (the grouping of `verification/FR-9153`, on the base from `name-a-warning-before-its-end`); a group the 3-day notice already names is not reported again.
- [x] 1.2 Write `testing/FR-1071/S1` and `S2` first in the same file, then add the `cliff:` default (200) and the cross-file count by date. Verify S1 and S2. Oracle: counting per file instead of across files reports nothing in S1 (150 and 90 are each under 200).
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping/debt.ex -- cliffs/3 counted the rows of each date per file instead of across files
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping_debt_test.exs:166 -- "a date more than 200 rows share across files"
  Fault runs 2026-12-13 (`lagrange-lane-run lagrange files:packages/gatehouse/test/gatehouse/bookkeeping_debt_test.exs`): per-file counting 11/12; red on the base, S1 failing (S2 holds on the base: no cliff reported), green 12/12 with `endings_test.exs` and `bookkeeping_debt_init_test.exs` (17 tests).
- [ ] 1.3 Move forced compile-connected edges to standing rows by design D3, once `close-the-ratchet-and-surface-follow-ups` lands `testing/FR-1049`, then rewrite every other row's `owner:` and `until:` notes by design D1 and D2 with one script kept under `ops/scripts/`, in one commit. Verify `mix gatehouse.step bookkeeping.debt` reports no cliff, that its early-warning findings name only dates from D2's table, and that `mix gatehouse.compile_connected`, `mix gatehouse.boundary_opt_outs` and the unlinked-scenario check report the same counts as before the commit. Oracle: a script that rewrites only the first match per key, or misses the `forced:` rows, leaves a date with more than 200 rows, which the cliff report names.
  Blocked: a person's schedule (design D4). On 2026-12-13 D2's batches B1 to B3 (2026-11-23, 11-30, 12-07) are past and B4 (12-14) is tomorrow, so writing D2's dates turns every gate red under `testing/FR-929`; the 1352 dated rows of the three files (1052 unlinked, 280 compile-connected, 20 boundary opt-outs, counted 2026-12-13) do not fit the five weekly dates left before 2027-01-15 under the cliff of 200. The cliff report of 1.2 names 2027-01-26 (400 rows) and 2027-01-27 (389).

## 2. Batches

Each batch task: pay each row by design D5. A row an SCR answers waits on
the person and moves by design D4. Verify the batch's rows are gone from
their files, the counts fell by that many, `mix precommit` passes, and
the batch's date no longer appears in the early-warning findings. Oracle
for every batch: lowering a count by re-recording rows with no test or
cut edge leaves the row's scenario unlinked or the edge measured, which
the scenario-links and compile-connected checks still report.

- [ ] 2.1 B1, by 2026-11-23: unlinked `testing` scenarios (174).
- [ ] 2.2 B2, by 2026-11-30: unlinked `accounts` (123) and `tenancy` (43).
- [ ] 2.3 B3, by 2026-12-07: unlinked `verification` (108), `observability` (12), `sandbox` (3), `webhooks` (1); compile-connected `lagrange_kernel` (46), `lagrange_storage` (6), `lagrange_model_access` (3), `lagrange_billing` (2), less the rows 1.3 made standing.
- [ ] 2.4 B4, by 2026-12-14: unlinked `model-access` (107), `metering` (51), `billing` (22).
- [ ] 2.5 B5, by 2026-12-21: unlinked `platform` (106), `web-shell` (15), `assets` (39).
- [ ] 2.6 B6, by 2027-01-04: compile-connected `lagrange_web_kit` (38) and `lagrange_admin_kit` (84), less the standing rows, joined with `pay-down-the-ratchet-rows` task 3.2; unlinked `operators` (43).
- [ ] 2.7 B7, by 2027-01-08: unlinked `engine` (81) and `admin-console` (55).
- [ ] 2.8 B8, by 2027-01-13: compile-connected `lagrange_engine` (99), `lagrange_hosting` (19) and `lagrange_resource` (13), less the standing rows, joined with `pay-down-the-ratchet-rows` task 3.3; unlinked `deployment` (63).
- [ ] 2.9 By 2027-01-15: confirm `declare-the-public-surface-in-one-place` tasks 1.3 and 3.2 have paid the 18 boundary opt-out rows; if not, put the date to the person as a question by design D4. Verify `ops/baselines/boundary_opt_outs.tsv` holds no row or only rows with a later date the person chose. Oracle: moving the rows to a later date with no person's answer is a date past the schedule's end, which D4 forbids.

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `openspec validate schedule-the-debt-before-its-dates --strict`, and `mix gatehouse.openspec.approve schedule-the-debt-before-its-dates --by orchestrator --check`.
