# Changelog

## Unreleased

- `mix igniter.install lagrange_model_access` registers `Lagrange.ModelAccess.Extension` in the product and writes its
  config keys the product does not set (`platform/FR-074`).
- `LagrangeMedia.*` moved in from `lagrange_media`, which is gone: model access
  was its only dependent. Module names are unchanged.
