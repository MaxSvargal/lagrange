## 1. Ratchet rows

- [x] 1.1 Write `packages/gatehouse/test/gatehouse/bookkeeping/debt_forced_test.exs` first for `testing/FR-1049/S1` to `S3` over fixture source files; S1 is red on `main`, where a row with no date fails. Then add the `forced:` class by design D1. Verify S1 to S3 and `testing/FR-929/S1` to `S3`. Oracle: matching the target module's name anywhere in the file passes S1 and also S2, whose fixture names the module outside the `policies` block.
  Verified: `debt_forced_test.exs` (FR-1049/S1 to S3) and `bookkeeping_debt_test.exs` (FR-929) pass.
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping/forced.ex -- the block match reads every module the file names, not the `<section>` block only
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping/debt_forced_test.exs:61 -- "an edge the policies block no longer names fails naming the row and the owner"
- [x] 1.2 Move the eight rows of `pay-down-the-ratchet-rows` D9 in `ops/baselines/compile_connected.tsv` to `forced:` by design D2, and delete their comment blocks' dates. Verify `mix gatehouse.step bookkeeping.debt` passes with the clock set to 2027-02-01 (the check's `today` option) and fails a ninth row given `forced: policies` on a file whose policies do not name its target. Oracle: marking every 2027-01-27 row `forced:` also passes the 2027-02-01 run, so the ninth fixture row is what shows the check reads the source.
  {no-behavior: data rows move to the class 1.1 adds; 1.1 holds the logic}
  Verified: `Debt.findings/2` over the repository with `today` 2027-02-01 reports no forced row (the remaining findings are the dated rows); `debt_forced_test.exs` fails a forced row on a source that does not name its target.
- [x] 1.3 Write `testing/FR-298/S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/cited_ids_test.exs`; red on `main`, where `api` is written as 9 and `ghost` is added. Then make `write/1` lower only by design D3. Verify S1 to S3. Oracle: writing `min(row, count)` without the missing-row case passes the `api` half of S3 and adds the `ghost` row.
  Verified: `cited_ids_test.exs` passes (S1 to S3, 9 tests).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/cited_ids.ex -- `write/1` takes a namespace with no row at its count
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/cited_ids_test.exs:69 -- "testing/FR-298/S3 writing never raises a row or adds one"
- [x] 1.4 Write `testing/FR-086/S1` to `S3` first in `packages/lagrange_test_kit/test/lagrange_test_kit/bucket_test.exs` against a stub admin API by design D4, then fix any behaviour the scenarios find. Verify S1 to S3 and that the `testing` row of `ops/baselines/cited_ids.tsv` still reads 0 (lowered by hand when this change was drafted, since the draft already holds the id). Oracle: a sweep that removes every `lagrange-test-*` bucket passes S2's first half and removes the live process's bucket, which S2 asserts is kept.
  Verified: `bucket_test.exs` S1 to S3 pass against a stub admin API; the scenarios found no behaviour to fix. `mix gatehouse.openspec.cited` prints no `testing` namespace (row 0, absent from `ops/baselines/cited_ids.tsv`).
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/bucket.ex -- `sweep/2` treats every `lagrange-test-*` bucket as dead
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/bucket_test.exs:155 -- "a dead run's bucket is emptied and removed, a live run's is kept"

## 2. Surface rows

- [ ] 2.1 Make `packages/lagrange_engine/surface.baseline` and `options.ceiling` true by design D5. Verify `mix gatehouse.step package_surface` reports nothing for `lagrange_engine` and the commit names `park-a-flow-on-a-spent-bound`. Oracle: raising the options row without rewriting the baseline also silences the count, so the baseline must hold an `option on_bound` line. {tier: standard}
  {no-behavior: a regenerated baseline and one row; or, when an unused option exists, its removal, which the existing `platform/FR-041` and surface tests grade}
- [ ] 2.2 Move each env read over its row into its package's Config module by design D6: `source_cache`, `lagrange_hosting`, the Stripe adapter in `lagrange_payments`, pubsub, `lagrange.signals` and the web kit's router data. Verify `mix gatehouse.step package_surface` reports no env read over a row and no row rose (`git diff` of the `surface.baseline` files shows only falls). Oracle: wrapping a read in a private helper of the same module hides it from a text match but not from `env_reads/1`'s AST walk, so `platform/FR-042/S1` must still pass unchanged.
- [ ] 2.3 Add a case to the dry-run test for `platform/FR-100/S1` with a product file that calls a dropped function through `alias ... as:` and through a multi-alias, red on `main`; then expand aliases by design D7. Verify `platform/FR-100/S1` and the new case. Oracle: matching the last segment of the name alone lists the call and also lists a same-named function of another module, so the case includes one.
- [ ] 2.4 Add a case to the snapshot test for `platform/FR-099/S1` with an `events/0` that returns another function's literal list, red on `main` with no `event` rows; then follow one call by design D8. Verify `platform/FR-099/S1` and the new case. Oracle: interpreting any remote call's result as an empty list passes the old cases and fails the new one.

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix openspec.check`, `mix gatehouse.openspec.ids` and `openspec validate close-the-ratchet-and-surface-follow-ups --strict`. Verify each exits 0. {tier: standard}
  {no-behavior: gate runs; no logic}
