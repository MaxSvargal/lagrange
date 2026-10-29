# Changelog

## Unreleased

- `mix lagrange_billing.upgrade <from> <to>` moves billing's config keys
  from `:lagrange_platform` to `:lagrange_billing` (`platform/FR-075`).
- `mix igniter.install lagrange_billing` registers `Lagrange.Billing.Extension` in the product and writes its
  config keys the product does not set (`platform/FR-074`).
- Split from `lagrange_platform`. Config keys `Lagrange.Billing`,
  `Lagrange.Billing.Rates`, `Lagrange.Billing.Payments` and
  `:sales_contact_url` move to `:lagrange_billing`; the old keys are read for
  one more pin and warn at boot.
