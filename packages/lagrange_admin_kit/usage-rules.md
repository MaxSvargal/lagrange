# lagrange_admin_kit usage rules

The operator console a product mounts: operator sign-in, step-up and idle
timeout, and the tenant, user, run, billing, webhook and observability pages.

- Mount it with one endpoint, `use LagrangeAdminKit.Endpoint, otp_app:,
  router:, product_admin:`, and name that endpoint in
  `config :lagrange_admin_kit, endpoint:`. The router `use`s
  `LagrangeAdminWeb.Routes` and puts the product's routes in
  `operator_routes`. The endpoint brings `/health`, the serving probe, the
  hardening headers, request id and telemetry, and the cookie `FR-001` requires;
  do not plug them again. Set `force_ssl` in `config/prod.exs` as for any endpoint.
- Add the product's own pages, run and tenant sections and prompt previews
  through the `LagrangeAdminWeb.ProductAdmin` DSL; its reference is
  `documentation/dsls/DSL-LagrangeAdminWeb.ProductAdmin.Dsl.md`. Read the
  declaration back with `LagrangeAdminWeb.ProductAdmin.Info`.
- A product screen is a `LagrangeAdminWeb.LiveResource` over an Ash
  resource, declared in the product's `ProductAdmin`; an undeclared one fails
  compilation. Every write is a named item action run as the resource's own
  action; delete, edit and new are refused whatever the policies say.
- A sensitive item action asks for the step-up on click
  (`LagrangeAdminWeb.ScreenGuard`); never add a write that bypasses it.
- Do not call the kit's own live views, components or plugs from product
  code: they change without notice. Build on the declaration and the
  modules above.
