## 1. Tags

- [ ] 1.1 Tag `Lagrange.Engine.Flow.Info` and `Lagrange.Passkeys` `:public`, and `LagrangeMedia.Cost` and `LagrangeGen.Encapsulated.Check` `:extension`. Verify: `mix gatehouse.tier --surface` lists all four.
- [ ] 1.2 Make `Lagrange.Accounts.Notification.recipients/3` public, by a tag or by a public facade with a `facade:` pointer. Verify: `mix gatehouse.tier --surface` lists the module that carries it.

## 2. New entry points

- [ ] 2.1 Add `Lagrange.Billing.subscribe/1`. Verify: a test subscribes, grants credits to the tenant, and receives `{:billing_changed, tenant_id}`.
- [ ] 2.2 Add `Lagrange.Platform.Test.reset_serving/0`. Verify: a test serves a model, calls it, and finds no served model left.

## 3. Surface

- [ ] 3.1 Add the `api.snapshot` rows and one changelog entry for each package. Verify: `mix gatehouse.api` passes.
- [ ] 3.2 In Reelsberry at this commit, `mix gatehouse.tier --ceiling openspec/internal-framework-references.ceiling` names none of the seven modules. Verify: the named count falls by 10 (the 12 references minus the 2 owned by the dependency). {no-behavior: a measurement} {tier: standard}

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate publish-the-internals-products-still-name --strict`. Verify: each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
