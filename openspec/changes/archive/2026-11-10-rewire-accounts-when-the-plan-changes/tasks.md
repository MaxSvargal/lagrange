## 1. Claim and roles follow the plan

- [x] 1.1 Write `platform/FR-237/S1` to `S3` first in `packages/lagrange_gen/test/lagrange_gen/accounts_test.exs`, over `LagrangeGen.Accounts.wire/3` on file maps built from the fixture plans; S1 and S2 are red where `absent/2` keeps the old file. Then add `regenerated/3` by design D1 and route `claim.ex` and `roles.ex` through it. Verify S1 to S3 and the accounts goldens. Oracle: the claim's resource list equals `followers/1` of the new plan in S1; S3's file equals its input bytes.
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/accounts.ex -- boolean `false` -> `true` in LagrangeGen.Accounts.generated/4, line 190
  Caught-by: packages/lagrange_gen/test/lagrange_gen/accounts_test.exs:288 -- "platform/FR-237 platform/FR-237/S3 a claim moved elsewhere is not written again at its old path"

## 2. gen.plan rewires

- [x] 2.1 Write `platform/FR-238/S1` and `S2` first in `packages/lagrange_gen/test/lagrange_gen/plan_accounts_test.exs` with `Igniter.Test`; S1 is red where `gen.plan` never wires accounts. Then compose the wiring by D2. Verify S1 and S2. Oracle: the set of changed paths Igniter reports equals the claim and the seeds in S1 and holds no accounts path in S2.
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.plan.ex -- default_return `if LagrangeGen.Plan.accounts?(plan) do LagrangeGen.Accounts.Igniter.rewire(igniter, plan) else igniter end` -> `nil` in Mix.Tasks.LagrangeGen.Gen.Plan.accounts/2, line 45
  Caught-by: packages/lagrange_gen/test/lagrange_gen/plan_accounts_test.exs:90 -- "platform/FR-238/S1 an entity moved to its organization is neither seeded nor claimed"

## 3. Gates

- [x] 3.1 Run `mix gatehouse.openspec.id_next platform --peek` and confirm `platform/FR-237` and `FR-238` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate rewire-accounts-when-the-plan-changes --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
