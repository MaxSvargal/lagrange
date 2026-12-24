## 1. Owner pages

- [ ] 1.1 Confirm `draw-every-record-page-as-a-screen` has landed and `LagrangeWeb.Screen` takes `refuse:` and item actions as its proposal says; if not, stop and record why in this task. {tier: standard}
  {no-behavior: precondition check}
  Blocked (2026-11-06, lane kit-harvest at f088c791d): `draw-every-record-page-as-a-screen` has 0 of 7 tasks done here, on `develop` and on `main`; `LagrangeWeb.Screen` in `packages/lagrange_web_kit/lib/lagrange_web/screen.ex` takes no `refuse:` option. Tasks 1.2 to 2.1 wait for it.
  Superseded (2026-11-11, `remove-the-record-screen`): the draft is closed and `LagrangeWeb.Screen` deleted. Confirm instead that `move-the-pages-out-of-the-platform` leaves record pages in `LagrangeGen`; if it moves them into the products, this change moves with them.
  Blocked (2026-12-03, lane give-each-steward-trigger-one-action at 46282fbd4c): `move-the-pages-out-of-the-platform` (0 of 5 tasks done) takes `LagrangeGen.RecordPages` into Axonn and stops `lagrange_gen` writing pages, so a generated owner page in `LagrangeGen` is the shape it removes. Tasks 1.2 and 1.3 wait for a decision: move this change to Axonn with the record pages, or keep the owner area pages in `lagrange_gen`.
  Decided (2026-12-03, orchestrator): this change stays blocked; its owner pages move to Axonn with the record pages after `move-the-pages-out-of-the-platform` lands, and tasks 1.2 and 1.3 are rewritten there.
- [ ] 1.2 Write `platform/FR-242/S3` first in `packages/lagrange_gen/test/lagrange_gen/owner_pages_test.exs`; it passes today and must keep passing. Then add the `owner_page` key and the owner-area bypass by design D2. Verify S3. Oracle: the ordinary submission's response is the policy refusal, and the row is unchanged in the repo.
  Fault-injection: the bypass checks `actor_present()` instead of the attribute, and then S3's signed-in person cancels the booking.
  Caught-by: `packages/lagrange_gen/test/lagrange_gen/owner_pages_test.exs`.
- [ ] 1.3 Write `platform/FR-242/S1` and `S2` first; red where no owner page exists. Then add `LagrangeGen.OwnerPages` by D1 and D3, applied by `gen.plan` and `gen.owner_area`. Verify S1 and S2 and the owner area goldens. Oracle: the listed row ids equal every booking id in the repo in S2; the booking's state read from the repo after S1 is cancelled.
  Fault-injection: the page reads with the visitor's actor, and then S2 lists no rows.
  Caught-by: `packages/lagrange_gen/test/lagrange_gen/owner_pages_test.exs`.

## 2. Gates

- [ ] 2.1 Run `mix gatehouse.openspec.id_next platform --peek` and confirm `platform/FR-242` is still this change's, renumbering spec, contract and tasks if another change took it. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate give-the-owner-every-record-it-manages --strict`. Verify each exits 0. {tier: standard}
  {no-behavior: gate runs; no logic}
