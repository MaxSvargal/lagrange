# Changelog

## Unreleased

- `LagrangeTestKit.TenantIsolation.assert_isolated/2` proves every resource
  of a product's domains that declares `isolated?(true)` across two tenants,
  failing on any read, update or destroy that reaches another tenant's row
  and printing what it skipped (`testing/FR-296`).
