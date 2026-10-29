# Changelog

## Unreleased

- `mix igniter.install lagrange_admin_kit` mounts the operator console: the
  `<Prefix>AdminWeb` router, product admin and endpoint when absent, `config
  :lagrange_admin_kit, endpoint:` and the endpoint's session, PubSub and
  secret keys the product does not set (`platform/FR-074`).

### Breaking

- Removed, as nothing in Lagrange or its products calls them:
  `LagrangeAdminWeb.AgentsLive.Provenance.inherited_from/2`,
  `LagrangeAdminWeb.AtlasLive.Shared.plans/0` and
  `LagrangeAdminWeb.CoreComponents.translate_errors/2`.
