# Changelog

## Unreleased

- `mix igniter.install lagrange_admin_kit` mounts the operator console: the
  `<Prefix>AdminWeb` router, product admin and endpoint when absent, `config
  :lagrange_admin_kit, endpoint:` and the endpoint's session, PubSub and
  secret keys the product does not set (`platform/FR-074`).
