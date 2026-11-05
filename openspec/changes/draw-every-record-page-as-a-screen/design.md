## Context

`derive-screens-from-declarations` added `LagrangeWeb.Screen` over
AshBackpex 0.2.0 and left two follow-ups: tenant-scoped resources and
the generator. The admin kit had its own AshBackpex base before the
screen existed.

## Decisions

### D1. Tenant from the session, through the adapter's options

AshBackpex's adapter calls Ash with the options the live resource
returns. The screen's `__before_compile__` adds `tenant:` from the
socket's signed-in organization to every read and changeset it builds,
the way `actor:` is added today. Alternative: a policy-only scope
without a tenant (rejected: attribute multitenancy needs the tenant on
every query, or Ash raises).

### D2. The generator writes declarations

`gen.entity` and `gen.page` render one screen module from the plan
entity's fields and relations; `has_many` rows become AshBackpex
panels or an item action link. `RecordPages` and its EEx templates are
deleted with their tests, replaced by `web-shell/FR-419` tests.

Three `RecordPages` functions outlive the record pages and move first:
`boards/1` and `views/1` (`record_pages.ex:20-23`, the plan's board and
assigned-to-me views) and `linked/2` (`record_pages.ex:87`, which puts
the views' links in the layout). A screen still has a board and the
reader's rows, and a product calls `linked/2` (its `surface.baseline`
row is `product`). They move, with their tests, to
`LagrangeGen.Screens`, the generator module that writes screens, not
to `LagrangeWeb.Screen`: they read the generator's plan, and the web
kit names no generator module. An upgrader rename step
(`Lagrange.Product.Upgrade.rename_call/3`) rewrites a product's
`LagrangeGen.RecordPages.linked/2` call. Only then is `RecordPages`
deleted.

### D3. The admin base wraps the screen

`LagrangeAdminWeb.LiveResource.__using__/1` becomes
`use LagrangeWeb.Screen, refuse: [:new, :edit, :delete]`, keeping its
`@after_verify` page declaration check and `offer?/2`. `refuse:` is a
new screen option; a product screen has none by default.

The effect page (`effect_run_live.ex`) is one of these record pages.
`put-the-outbox-on-oban` lands first and leaves it unedited: the
outbox receipt keeps the `retry` and `discard` actions (now acting on
the Oban job) and exposes `state`, `attempts` and `last_error` as
calculations, so the page converts like any other record page.

## Reuse record

- AshBackpex 0.2.0 and Backpex 0.20.0: fields, panels, item actions.
- `LagrangeWeb.Screen` (`web-shell/FR-417`) and `lagrange_screens/1`.
- `ash_phoenix.gen.live` considered for D2 (rejected: it writes the
  LiveView code this change stops writing).

## Enforcement

- `web-shell/FR-418` and `FR-419`: web kit and gen tests with a fixture
  product.
- `admin-console/FR-062/S2`: a test over the admin kit's modules.

## Risks / Trade-offs

- [AshBackpex tenant support] if the adapter drops `tenant:` on some
  path, S1 finds it; the fix goes upstream with a local patch until it
  lands.
- [Generated page features lost] the boards view of staged entities has
  no AshBackpex equivalent; it stays a `live_view:` page the generator
  writes until a screen view exists.

## Migration Plan

Tenant support first, then the admin base, then the generator.

## Open Questions

None.
