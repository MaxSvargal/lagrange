# Changelog

## Unreleased

- The starter's test repo connects as `<app>_app` and reads
  `LAGRANGE_TEST_DB_*`, the role `mix lagrange.db.roles` creates.

- `Lagrange.Platform.Application.boot!/0` loads the product declaration and
  refuses to boot when `config :lagrange_platform, product:` is unset or not a
  `Lagrange.Product` module, listing every failing boot check at once
  (`platform/FR-068`).
- `Lagrange.Platform.Application.children/3` starts
  `Lagrange.Storage.Repository.Guard` first, under the id `:repository_guard`,
  so a product that still lists the guard itself boots unchanged.
- `Lagrange.Platform.Config.product_name/0` defaults to the declared identity
  name instead of `"Lagrange"`; the MCP `serverInfo.name`, the admin root's
  `data-app` and the identity mail's brand read it (`platform/FR-069`). The
  sign-in banner shows `product_name:` when it is configured and no text
  otherwise.
- `boot!/0` also refuses to boot when `identity_base_url`, `identity_from` or
  the `Lagrange.Metering.Changes.DeidentifyTenantRecords, key:` (at least 32
  bytes) is unset, naming each key (`platform/FR-070`).
- Exchange rates move to `config :lagrange_platform, Lagrange.Billing, rates:`.
  The old `Lagrange.Billing.Rates, rates:` key is still read when the new one
  is unset, for one pin; when both are set the new one wins and the boot logs
  a warning naming the old key.
- The platform's sweeps (both passkey challenge expiry workers, the
  idempotency-key prune and the asset sweep) run on a new `maintenance: 1`
  queue, and the platform no longer declares `hosting_reconcile`
  (`platform/FR-071`). A product that keeps `hosting_reconcile` drains the
  jobs already enqueued there; elsewhere the next scheduled run goes on
  `maintenance`.
