## 1. Billing extension

- [x] 1.1 `Lagrange.Billing.Extension` with queues, crontab, routes, `provides`, `requires`; remove billing from the kernel lists. Verify: tests keyed `platform/FR-072/S1` and `platform/FR-077/S1` with billing; axonn's queues and crons unchanged; oracle: the two lists.
  - Decided 2026-10-29: the extension lives in `lagrange_platform` beside `Lagrange.Storage.Extension`, and `Lagrange.Platform.Application`'s default set gains it, so a product without an `extensions` section (axonn) keeps `billing_events: 2` and the renewal sweep.
  - Decided 2026-10-29: no `routes/0`. Lagrange has no platform Stripe route or inbound source today (ProviderEvent is read-only history); `/webhooks/:source` answers 404 for a source nobody declares, which is the opt-out behaviour.
  - Decided 2026-10-29: the kernel declares `provides: [:metering]` so billing's `requires: [:metering]` holds; `Lagrange.Platform.Config.jobs/0` keeps the billing queue and cron for one pin.
  - Decided 2026-10-29: the rates boot check moves into the extension (`Lagrange.Billing.Extension.rates`).
- [x] 1.2 The boot check logs default extensions a declaration leaves out. Verify: test asserts the log line.
  - Decided 2026-10-29: one `warn` per left-out default, Storage included; a product with no section logs nothing.
- [x] 1.3 `seed_plans` refuses and the Stripe route is absent when billing is not registered. Verify: tests keyed `platform/FR-077/S2`, `S3`; oracle: the error tuple, an untouched plans table and the 404.
  - Decided 2026-10-29: `seed_plans` reads the product declaration itself in `lagrange_platform`, which cannot call `Lagrange.Platform.Application` in `lagrange_model_access`.
- [x] 1.4 CHANGELOG Unreleased. Verify: `mix precommit` passes. {no-behavior: docs}
