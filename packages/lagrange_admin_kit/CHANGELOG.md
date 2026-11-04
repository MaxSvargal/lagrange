# Changelog

## Unreleased

- `use LagrangeAdminKit.Endpoint` answers `GET /health` ahead of the session and
  router (`admin-console/FR-061`).
- The endpoint's `:session_options` config is optional, and the kit holds the
  cookie to `admin-console/FR-001`: `same_site`, `secure`, `http_only`, `store` and
  `domain` no longer take the product's value. A configured key or salt stays.
- `check_origin: false` on the admin endpoint fails the compile (`admin-console/FR-001`).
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
