# Changelog

## Unreleased

- `lagrange_platform` is split into `lagrange_kernel`, `lagrange_billing` and
  `lagrange_storage`, and depends on all three.

### Breaking

- `Lagrange.Accounts.IdentityUrl.base_url/0`,
  `Lagrange.Metering.Changes.DeidentifyTenantRecords.key/0`,
  `Lagrange.Platform.Drain.paused/1`, `Lagrange.Platform.Repo.PoolSize.check/1`
  and `Lagrange.Product.Info.capabilities/1` are internal to `lagrange_kernel`:
  only `Lagrange.Platform.Application`, now in the kernel, calls them.
