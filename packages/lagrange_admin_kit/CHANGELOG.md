# Changelog

## Unreleased

- `mix igniter.install lagrange_admin_kit` mounts the operator console: the
  `<Prefix>AdminWeb` router, product admin and endpoint when absent, `config
  :lagrange_admin_kit, endpoint:` and the endpoint's session, PubSub and
  secret keys the product does not set (`platform/FR-074`).

### Breaking

- `LagrangeAdminWeb.Telemetry` is gone, with its `metrics/0` and `start_link/1`:
  `metrics: Lagrange.Observability.Telemetry` replaces it, with no child to start
  (`platform/FR-094`).

- Operator sign-in and enrollment read `config :lagrange_kernel,
  :operator_password_auth?` and the kernel's identity keys.

- Removed, as nothing in Lagrange or its products calls them:
  `LagrangeAdminWeb.AgentsLive.Provenance.inherited_from/2`,
  `LagrangeAdminWeb.AtlasLive.Shared.plans/0` and
  `LagrangeAdminWeb.CoreComponents.translate_errors/2`.
