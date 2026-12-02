# Changelog

## Unreleased

- Depends on `lagrange_boundary` at compile time: `LagrangeAdminKit` and `LagrangeAdminWeb` are `use Lagrange.Boundary` with Boundary's checks on, no longer opted out, and export the modules tagged `tier: :public` or `tier: :extension` (`platform/FR-144`). `LagrangeAdminWeb.OperatorAuth`, `LagrangeAdminWeb.Plugs.IdleTimeout` and `LagrangeAdminWeb.Pages` are tagged `tier: :extension`: the router `use LagrangeAdminWeb.Routes` writes calls them.
- Opening the audit log, its list or the page of one entry, leaves a `read`
  entry for the operator, once an hour (`operators/FR-020`).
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
- `LagrangeAdminWeb.Format.form_error/2` takes the fields a dialog draws an
  input for and also returns the refusals on every other field, each named by
  its field; `form_error/1` returns every refusal.

### Breaking

- `lagrange_admin_kit/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- `LagrangeAdminWeb.Telemetry` is gone, with its `metrics/0` and `start_link/1`:
  `metrics: Lagrange.Observability.Telemetry` replaces it, with no child to start
  (`platform/FR-094`).

- Operator sign-in and enrollment read `config :lagrange_kernel,
  :operator_password_auth?` and the kernel's identity keys.

- Removed, as nothing in Lagrange or its products calls them:
  `LagrangeAdminWeb.AgentsLive.Provenance.inherited_from/2`,
  `LagrangeAdminWeb.AtlasLive.Shared.plans/0` and
  `LagrangeAdminWeb.CoreComponents.translate_errors/2`.
