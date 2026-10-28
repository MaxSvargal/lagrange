## 1. Boundary inside axonn (stage 1)

- [ ] 1.1 Confirm `stripe_connect.ex` and `payment_webhook.ex` depend only on `lagrange_payments`. Verify: `git grep "Axonn.Billing" -- apps/axonn/lib/axonn/hosting` is empty. {no-behavior: audit}
- [ ] 1.2 Create the `lagrange_hosting` package skeleton and define `Lagrange.Hosting.Product` with the five callbacks. axonn implements it and routes its builder calls through it (`register-hosting-as-an-extension` 1.1). Verify: the package compiles; `mix gatehouse.api` lists the behaviour.
- [ ] 1.3 `Lagrange.Hosting.Extension` declares hosting's children, queues, crons, routes, `provides: [:app_hosting]` and a boot check that a port module is configured. Verify: tests keyed `platform/FR-034/S3`, `S4`; oracle: started children and the boot message.

## 2. Move (stage 2)

- [ ] 2.1 Move the generic modules and `Axonn.Routing` into the package as `Lagrange.Hosting.*`, with their tests. Verify: the package suite passes, and the boundary test finds no `Axonn.` reference.
- [ ] 2.2 Add the expansion migration template that renames stored `oban_jobs.worker` and `effect_runs.resource` names; axonn runs it. Verify: a migration test renames a fixture job row and a fixture effect row, and a second run changes nothing.

## 3. Contract (stage 3, next release)

- [ ] 3.1 Add the contraction migration template, an idempotent rerun that also renames rows written by an old node during the window. Verify: its test passes on a database that has already been renamed.
