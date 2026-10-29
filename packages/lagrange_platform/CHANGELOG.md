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

### Breaking

- `Lagrange.Effects.Run` is `Lagrange.Outbox.Run`, with `prune_cutoff/0`; the
  `effect_runs` table and the `effects` queue keep their names
  (`platform/FR-021`).
- The run retention age is read from
  `config :lagrange_platform, Lagrange.Outbox, retention_days:`, no longer
  under `Lagrange.Effects` (`platform/FR-026`).

### Deprecated

- `Lagrange.Effects` is `Lagrange.Outbox`, and `Lagrange.Effects.Outbox` is
  `Lagrange.Outbox` too: list `Lagrange.Outbox` in
  `config :lagrange_platform, ash_domains:` and set
  `config :lagrange_resource, effects_outbox: Lagrange.Outbox`. Both old
  modules delegate until the next version, which removes them.
- `Lagrange.Effects.Workers.RunEffect` is `Lagrange.Outbox.Workers.RunEffect`.
  The old worker runs the jobs stored under its name until the next version.
  Copy `priv/templates/migrations/move_jobs_to_the_outbox_worker.exs` into
  the product's migrations with this version, and
  `move_the_old_slot_jobs_to_the_outbox_worker.exs` one release later,
  renaming `MyApp.Repo` to the product's repo. Roll back to an older version
  only after running the first one's `down`.
