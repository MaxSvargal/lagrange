## 1. Owner pages

- [ ] 1.1 Confirm `move-the-pages-out-of-the-platform` leaves record pages in `LagrangeGen`; if it moves them into the products, stop and record in this task that this change moves with them.
  {no-behavior: precondition check}
- [ ] 1.2 Write `platform/FR-242/S3` first in `packages/lagrange_gen/test/lagrange_gen/owner_pages_test.exs`; it passes today and must keep passing. Then add the `owner_page` key and the owner-area bypass by design D2. Verify S3. Oracle: the ordinary submission's response is the policy refusal, and the row is unchanged in the repo.
  Fault-injection: the bypass checks `actor_present()` instead of the attribute, and then S3's signed-in person cancels the booking.
  Caught-by: `packages/lagrange_gen/test/lagrange_gen/owner_pages_test.exs`.
- [ ] 1.3 Write `platform/FR-242/S1` and `S2` first; red where no owner page exists. Then add `LagrangeGen.OwnerPages` by D1 and D3, applied by `gen.plan` and `gen.owner_area`. Verify S1 and S2 and the owner area goldens. Oracle: the listed row ids equal every booking id in the repo in S2; the booking's state read from the repo after S1 is cancelled.
  Fault-injection: the page reads with the visitor's actor, and then S2 lists no rows.
  Caught-by: `packages/lagrange_gen/test/lagrange_gen/owner_pages_test.exs`.

## 2. Gates

- [ ] 2.1 Run `mix gatehouse.openspec.id_next platform --peek` and confirm `platform/FR-242` is still this change's, renumbering spec, contract and tasks if another change took it. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate give-the-owner-every-record-it-manages --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
