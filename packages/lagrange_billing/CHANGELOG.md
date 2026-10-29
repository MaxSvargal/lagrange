# Changelog

## Unreleased

- Split from `lagrange_platform`. Config keys `Lagrange.Billing`,
  `Lagrange.Billing.Rates`, `Lagrange.Billing.Payments` and
  `:sales_contact_url` move to `:lagrange_billing`; the old keys are read for
  one more pin and warn at boot.
