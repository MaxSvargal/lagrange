# Changelog

## Unreleased

- `Lagrange.Env.renamed/2` reads a `LAGRANGE_` name before its `AXONN_` name until 2026-12-31 (`deployment/FR-121`).
- `Lagrange.Config.product_slug/0`: `product_name/0` as a host path segment.

### Breaking

- `Lagrange.Extension` gains two optional callbacks: `boot/0`, run once the
  boot checks pass, and `running/0`, the run ids a drain waits for.
  `children/1` is given `oban:`, the product's Oban config. A package lists
  its extensions under its application env `lagrange_extensions:`.
- `Lagrange.Config.product_app/0` and `product_name/0` read
  `config :lagrange_kernel`. `fetch_env!/2` raises
  `"<key> under <app> is not set"`.

- Removed, as nothing in Lagrange or its products calls them:
  `Lagrange.Resource.Objectives.edits/1` and
  `Lagrange.Resource.Verification.Info.ensures/1`.

### Deprecated

- `Lagrange.Config.fetch_env/2` reads a `:lagrange_kernel` key under
  `:lagrange_platform` when it is unset, until 2026-12-31.
