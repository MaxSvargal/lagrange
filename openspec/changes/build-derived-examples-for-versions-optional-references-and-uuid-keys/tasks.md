## 1. Behaviour (`verification/FR-9159`, `verification/FR-9160`, `verification/FR-9161`)

- [x] 1.1 Write `verification/FR-9159/S1`, `verification/FR-9160/S1` and `S2`, `verification/FR-9161/S1` first in `test/lagrange/examples/derived_inputs_test.exs` (app `lagrange_resource`), red on the base. Then build the version of a restore action (design D1), seed only required references (D2), and suffix only string identity values (D3). Fault-injection plan: drop each of the three fixes in turn. {tokens: 40000}
  Verify: `cd packages/lagrange_resource && ERL_AFLAGS='+S 2:2' mix test test/lagrange/examples` green (94 tests); the four scenarios red on `dev1/main` `f600848d99`.
  Decision: an optional reference is also dropped from the draw, not only from the seeded rows, so the base never names a random parent id.
  Decision: `another_tenant_reference_test.exs`'s fixture change `WriteThenRefuse` passes a changeset with no `work_schedule_id` through, because the base no longer sets that optional reference.
  Fault-injection: `versions/2` in `Generated` returns nil; FR-9159/S1 went red (`{:invalid, :version_id}`). Second: `parents/2` without the `required` filter; FR-9160/S1 went red. Third: `required/2` returns no field; FR-9160/S1 and S2 went red. Fourth: `unique/2` without the type check; FR-9161/S1 went red.
  Caught-by: `test/lagrange/examples/derived_inputs_test.exs` (the restore base passes; create and move leave the optional parent unset and pass; nest seeds its required parent and store; a uuid identity key stays whole).

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate build-derived-examples-for-versions-optional-references-and-uuid-keys --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
