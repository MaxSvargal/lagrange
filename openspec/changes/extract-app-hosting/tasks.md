## 1. Boundary inside axonn (stage 1)

- [ ] 1.1 Confirm `stripe_connect.ex` and `payment_webhook.ex` depend only on `lagrange_payments`. Verify: `git grep "Axonn.Billing" -- apps/axonn/lib/axonn/hosting` is empty. {no-behavior: audit}
- [ ] 1.2 Define `Lagrange.Hosting.Product` with the five callbacks, and route axonn's five builder calls through it. Verify: axonn hosting suites pass unchanged, and `git grep -E "Axonn\.(Studio|Design)" -- apps/axonn/lib/axonn/hosting` names only files that stay; oracle: the suite results.
- [ ] 1.3 Register hosting as an axonn-local extension. Verify: test keyed `platform/FR-034/S3` passes, and axonn's started children, queues and crons are unchanged.

## 2. Move (stage 2)

- [ ] 2.1 Move the generic modules and `Axonn.Routing` into the package as `Lagrange.Hosting.*`, with their tests. Verify: the package suite passes, and the boundary test finds no `Axonn.` reference.
- [ ] 2.2 Add the expansion migration that renames stored worker and effect names. Verify: a migration test renames a fixture job row.

## 3. Contract (stage 3, next release)

- [ ] 3.1 Add the contraction migration, an idempotent rerun. Verify: its test passes on a database that has already been renamed.
