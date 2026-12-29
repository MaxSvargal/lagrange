## 1. Behaviour (`verification/FR-10454`)

- [x] 1.1 Write `verification/FR-10454/S1` to `S5` and the kept-law case first in `packages/lagrange_resource/test/lagrange/resource/document_laws_test.exs`, red on the base (the option `on:` does not exist there; without it the silent engine passes every law). Then `Generator.document/2`, `Generator.lines/1`, `Given.document/3`, `TenantRows.compared/2`, `moved?/3`, `moved!/3`, the option `on:` on the four laws, the loaded measure in `ActionLaws`. Fault-injection plan: draw `Generator.row/2` instead of `document/2` (the kept-law case fails: no draw moved), drop the load in `ActionLaws.measure/4` (S3 passes, the test fails), compare only the domain in `TenantRows.compared/2` (S5 fails). {tokens: 60000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_resource/test/lagrange/resource/document_laws_test.exs,packages/lagrange_resource/test/lagrange/resource/action_laws_test.exs,packages/lagrange_engine/test/lagrange/engine/declared_laws_test.exs` green on a seat.
  Lane lglawdoc-1219 (2026-12-19): done, left unticked while the change is a draft. Local run of both files 10 of 10 green; each fault below was put in, the named test went red, the code was restored.
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generator.ex:126 -- `lines/1` returns no relationship, so a document is drawn without lines
  Caught-by: packages/lagrange_resource/test/lagrange/resource/document_laws_test.exs:218 -- the kept-law case fails: no draw moved a row of Books
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/action_laws.ex:156 -- the measure is evaluated without loading its aggregate
  Caught-by: packages/lagrange_resource/test/lagrange/resource/document_laws_test.exs:239 -- the leaky unpost passes the inverse law
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/tenant_rows.ex:36 -- `compared/2` leaves out the resources the relationships reach
  Caught-by: packages/lagrange_resource/test/lagrange/resource/document_laws_test.exs:251 -- the order-dependent movements commute
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/tenant_rows.ex:55 -- `moved!/3` never raises
  Caught-by: packages/lagrange_resource/test/lagrange/resource/document_laws_test.exs:223 -- the silent engine passes every law

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate law-draws-a-document-with-its-lines-and-the-rows-it-moves --strict`, and the precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
