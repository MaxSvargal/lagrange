# Changelog

## Unreleased

- `mix lagrange.doctor` (in `lagrange_model_access`, beside the boot) runs
  every boot check without starting the tree and prints one `ok|warn|fail`
  line each, or JSON with `--json`; `--env` and `--skip` choose the config
  and the checks (`platform/FR-073`). `boot!/0` runs the delegated CLI and
  stop-grace checks in the same list, so one raise reports them too.

- A product declaration's `extensions` section registers each
  `Lagrange.Extension`, in start order; without it the default set runs, and
  an empty one runs the kernel only (`platform/FR-072`). A module that does
  not implement the contract, or one named twice, fails compilation.
- `Lagrange.Platform.Kernel` holds the platform services' queues and crontab;
  `Lagrange.Platform.Config.jobs/0` reads them from it for one pin.
- `Lagrange.Storage.Extension` registers storage's Ash domains.
- `Lagrange.Platform.Migrations.paths/1` derives the layers from the
  registered extensions when `migration_apps` is unset and the product
  declares an `extensions` section; tenant content adds each extension's
  `tenant_content/0`.
- `mix lagrange.gen.extension APP` scaffolds an extension package.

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
