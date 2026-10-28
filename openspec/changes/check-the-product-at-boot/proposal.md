## Why

A release with no `config :lagrange_platform, product:` boots, then raises on
the first signup mail, charge, meter write or inbound webhook, because
`Lagrange.Product.Declaration.load!/0` reads the key lazily. Reelsberry runs
that way outside test today. Pages, passkey prompts and the TOTP issuer read
a second name, `product_name:` (default `"Lagrange"`), so a product that sets
only its declaration shows "Lagrange" to its customers. The MCP server and the
admin root still say "axonn".

Depends on: none.

## What Changes

- `boot!/0` loads the product declaration and runs a list of boot checks over
  it. A missing or invalid `product:` stops the boot with a message naming the
  key and the module to set it to.
- Boot checks are a list of functions over the declaration, so a later
  extension contract (`design-the-extension-contract`) contributes its own
  without a second validator.
- Every name a person sees (page titles, passkey relying-party name, TOTP
  issuer, mail sender name, MCP `serverInfo.name`, the admin root's
  `data-app`) comes from the declaration's identity name. `product_name:`
  stays as an override and defaults to that name instead of `"Lagrange"`.
- `Lagrange.Storage.Repository.Guard` joins the shared `children/3`, so every
  product gets the git check axonn adds by hand.

## Non-Goals

- Checking that each declared inbound source has a mounted route: routes are
  the extension contract's job.
- Removing `product_name:`; `auth_overrides.ex` reads it at compile time.
- Moving the supervision tree out of `lagrange_model_access`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-068` (the product is checked at boot) and
  `platform/FR-069` (one product name wherever a person sees one).

## Impact

`packages/lagrange_model_access/lib/lagrange/model_access/platform_application.ex`,
`packages/lagrange_platform/lib/lagrange/product/declaration.ex`,
`packages/lagrange_platform/lib/lagrange/platform_config.ex`,
`packages/lagrange_engine/lib/lagrange/engine/mcp.ex`,
`packages/lagrange_admin_kit/lib/lagrange_admin_web/components/layouts/root.html.heex`.
axonn drops its own `Storage.Repository.Guard` child. Reelsberry pairs this
with `register-the-product`.

## Consumers

- axonn: `apps/axonn/lib/axonn/application.ex` calls `boot!/0` and adds the guard itself.
- Reelsberry: `apps/reelsberry/lib/reelsberry/application.ex` calls `boot!/0` and sets no product.

Cost: one boot-check list in `boot!/0`, one fallback in `product_name/0`.
Escape hatch: a product sets `product_name:` to show a different name.
