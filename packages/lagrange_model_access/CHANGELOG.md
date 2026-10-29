# Changelog

## Unreleased

- `LagrangeMedia.*` moved in from `lagrange_media`, which is gone: model access
  was its only dependent. Module names are unchanged.

### Breaking

- Removed, as nothing in Lagrange or its products calls them:
  `Lagrange.ModelAccess.Api.TenantKey.provider/0`,
  `Lagrange.ModelAccess.Api.Tools.builtin_names/0`,
  `Lagrange.ModelAccess.Backend.provider/1`,
  `Lagrange.ModelAccess.Backend.recorded_backends/0` and
  `Lagrange.ModelAccess.Cli.Events.redacted_thinking_marker/0`.
