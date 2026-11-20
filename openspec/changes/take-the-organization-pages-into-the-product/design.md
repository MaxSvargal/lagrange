## Context

The three pages share one non-visual core: bind a session after
`Lagrange.Accounts.Binding.bind/2` admits it, emit the binding telemetry
(`accounts/FR-063`), write the session through `LagrangeWeb.TenantSession`
and redirect to the stored `:return_to` or the product's home. Each status
for a refused binding or creation is part of the platform's contract
(`x-lagrange-*` headers, the same codes as `LoadScope`).

## Decisions

### D1: one helper module, not a headless controller

`LagrangeWeb.SessionBinding` holds functions a product controller calls.
A kit controller with product-supplied views would keep the routes in
Lagrange and leave the product a half page. Functions keep the route,
the markup and the words in the product.

### D2: the plug keeps its flash

`BindOrganization` flashes why a binding ended before redirecting to the
product's picker. It is the only wording left from the deleted module, so
the plug takes it, and its file joins the FR-444 allowlist as a shared
screen every product serves. The allowlist loses eight rows.

### D3: the kit's binding tests keep running

`accounts/FR-060`, `FR-063` and `FR-066` were checked through the kit's
picker. A test-only `LagrangeWeb.Test.PickerController` built on
`SessionBinding` takes its place, so the scenarios still exercise the
capability through a router.

## Risks

- A product on a newer pin that still names a deleted module fails to
  compile. Axonn and Reelsberry move in the same sweep; the CHANGELOG names
  the replacements.
