# Changelog

## Unreleased

- The package holds no tests and no code: it only depends on `lagrange_kernel`,
  `lagrange_billing`, `lagrange_storage` and `lagrange_resource`. It stays until
  axonn and Reelsberry drop it, then goes (`platform/FR-125`).
- `lagrange_platform` is split into `lagrange_kernel`, `lagrange_billing` and
  `lagrange_storage`, and depends on all three. Its config no longer lists
  the billing and storage domains under `:lagrange_kernel`; each package
  lists its own.

### Breaking

- `Lagrange.Accounts.IdentityUrl.base_url/0`,
  `Lagrange.Metering.Changes.DeidentifyTenantRecords.key/0`,
  `Lagrange.Platform.Drain.paused/1`, `Lagrange.Platform.Repo.PoolSize.check/1`
  and `Lagrange.Product.Info.capabilities/1` are internal to `lagrange_kernel`:
  only `Lagrange.Platform.Application`, now in the kernel, calls them.
