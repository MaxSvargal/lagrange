# Changelog

## Unreleased

- `lagrange_browser` is named with `env: Mix.env()` like its sibling path
  deps, so a product naming it the same way resolves without a conflict.

## 0.1.0

- The package: hosting moves out of axonn as `Lagrange.Hosting.*`, registered
  through `Lagrange.Hosting.Extension` with a `Lagrange.Hosting.Product` port
  (`platform/FR-034`).
- Configuration moves from `config :axonn` to `config :lagrange_hosting`, and
  telemetry events from `[:axonn, ...]` to `[:lagrange, ...]`.
- Migration templates rename the stored job and outbox names.
