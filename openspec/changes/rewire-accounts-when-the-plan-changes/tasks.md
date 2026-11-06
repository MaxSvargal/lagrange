## 1. Claim and roles follow the plan

- [ ] 1.1 Write `platform/FR-224/S1` to `S3` first in `packages/lagrange_gen/test/lagrange_gen/accounts_test.exs`, over `LagrangeGen.Accounts.wire/3` on file maps built from the fixture plans; S1 and S2 are red where `absent/2` keeps the old file. Then add `regenerated/3` by design D1 and route `claim.ex` and `roles.ex` through it. Verify S1 to S3 and the accounts goldens. Oracle: the claim's resource list equals `followers/1` of the new plan in S1; S3's file equals its input bytes.
  Fault-injection: the recognition compares without formatting, and then a generated file read back through Igniter's formatter counts as edited and S1 keeps it.
  Caught-by: `packages/lagrange_gen/test/lagrange_gen/accounts_test.exs`.

## 2. gen.plan rewires

- [ ] 2.1 Write `platform/FR-225/S1` and `S2` first in `packages/lagrange_gen/test/lagrange_gen/plan_accounts_test.exs` with `Igniter.Test`; S1 is red where `gen.plan` never wires accounts. Then compose the wiring by D2. Verify S1 and S2. Oracle: the set of changed paths Igniter reports equals the claim and the seeds in S1 and holds no accounts path in S2.
  Fault-injection: the composition runs before the entities are applied, and then S1's claim reads the old plan.
  Caught-by: `packages/lagrange_gen/test/lagrange_gen/plan_accounts_test.exs`.

## 3. Gates

- [ ] 3.1 Run `mix gatehouse.openspec.id_next platform --peek` and confirm `platform/FR-224` and `FR-225` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate rewire-accounts-when-the-plan-changes --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
