## 1. Foreign rows and own rows

- [ ] 1.1 Add to `packages/lagrange_app/test/support/probe_fixture.ex` a visitor resource that follows the account and an update operation with and without an ownership check. Write `platform/FR-221/S1` to `S3` first in `packages/lagrange_app/test/lagrange_app/probe_test.exs`; S1 and S2 are red where the unscoped clause copies `user_id`. Then change `foreign_row/2` by design D1. Verify S1 to S3 and the existing probe tests. Oracle: the foreign row's ownership values differ from the probe's own row's, read back from the fixture repo.
  Fault-injection: the drop list leaves out `user_id`, and then S2 reports another account.
  Caught-by: `packages/lagrange_app/test/lagrange_app/probe_test.exs`.
- [ ] 1.2 Write `platform/FR-222/S1` first; red where `own_row/2` with accounts returns nothing for the visitor scope. Then add the visitor clause by D2. Verify S1. Oracle: the report's submitted variants for the update include `filled` on a row whose `visitor_id` is the session's.
  Fault-injection: the clause seeds without the probe's `user_id`, and then a policy on the account refuses the probe's own row.
  Caught-by: `packages/lagrange_app/test/lagrange_app/probe_test.exs`.

## 2. Readable relation rows

- [ ] 2.1 Add a related resource readable by anyone and one readable by its account only to the fixture. Write `platform/FR-223/S1` and `S2` first; S1 is red where `foreign_ids/3` takes the first row. Then add the readability check by D3. Verify S1 and S2. Oracle: the set of relation values the probe submitted expecting a refusal holds no row `Ash.can?` admits for the probe's owner.
  Fault-injection: the check reads without the tenant, and then an organization-scoped related row reads as unreadable.
  Caught-by: `packages/lagrange_app/test/lagrange_app/probe_test.exs`.

## 3. Gates

- [ ] 3.1 Run `mix gatehouse.openspec.id_next platform --peek` and confirm `platform/FR-221` to `FR-223` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate aim-the-probe-only-at-rows-beyond-its-reach --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
