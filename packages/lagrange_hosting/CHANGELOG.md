# Changelog

## Unreleased

- `mix igniter.install lagrange_hosting` registers `Lagrange.Hosting.Extension`
  in the product; name the product's port in its `options:`
  (`platform/FR-074`).
## 0.1.0

- The package: hosting moves out of axonn as `Lagrange.Hosting.*`, registered
  through `Lagrange.Hosting.Extension` with a `Lagrange.Hosting.Product` port
  (`platform/FR-034`).
- Configuration moves from `config :axonn` to `config :lagrange_hosting`, and
  telemetry events from `[:axonn, ...]` to `[:lagrange, ...]`.
- Migration templates rename the stored job and outbox names.
