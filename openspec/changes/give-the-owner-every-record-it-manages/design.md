## Context

- `mix lagrange_gen.gen.owner_area` writes `OwnerController`,
  `OwnerHTML` with a `<ul class="owner-pages">` list, the `:owner`
  pipeline behind `ADMIN_PASSWORD`, and its test. Items insert a link
  into that list and routes under the pipeline
  (`LagrangeGen.Accounts.owner_area/2`, `LagrangeGen.Subscriptions`).
- `draw-every-record-page-as-a-screen` (approved) makes the generator
  write a `use LagrangeWeb.Screen` module per entity instead of record
  page code, and makes the admin base a screen with `refuse:` options.
  A screen authorizes each action with `Ash.can?` and works over a
  tenant-scoped resource.

## Decisions

### D1. One more screen per marked entity

`LagrangeGen.OwnerPages.files/3` writes
`lib/<app>_web/owner/<table>_screen.ex` as `use LagrangeWeb.Screen,
resource: ..., refuse: [:new]` with the plan's update and delete
actions as its item actions, a `live` route under the `:owner`
pipeline's live session, and the link in `OwnerHTML`, through the same
`Backend.wire/2` insertions the items use.

### D2. The owner-area actor

The `:owner` pipeline and its live session assign
`%{owner_area: true}` as the screen's actor. Each marked resource gets
`bypass actor_attribute_equals(:owner_area, true) do authorize_if
always() end` in its policies. No other actor can carry the attribute:
the `Who` struct has no such field.

### D3. Organization-scoped entities by tenant

For an organization-scoped entity the screen's mount takes an
`organization` parameter, lists organizations for the owner to pick
from, and passes the chosen one as the tenant.

## Reuse record

- `LagrangeWeb.Screen` (from `derive-screens-from-declarations` and
  `draw-every-record-page-as-a-screen`): the list, the item actions and
  their authorization.
- The `:owner` pipeline and the owner-pages list from `gen.owner_area`.
- `LagrangeGen.Backend.wire/2` insertions, as the items use them.
- Considered and not used: a controller and template pair like
  `OwnerAccountsController`. It would be a second record-page generator
  next to the screens the approved change moves to.

## Enforcement

- `platform/FR-242`:
  `packages/lagrange_gen/test/lagrange_gen/owner_pages_test.exs`, over a
  rendered fixture application with accounts, signed in to the owner
  area with the fixture's `ADMIN_PASSWORD`.

## Risks / Trade-offs

- [A bypass policy] widens what one actor may do; D2 keeps it to an
  actor only the owner pipeline builds, and S3 proves a signed-in person
  gains nothing.

## Migration Plan

After `draw-every-record-page-as-a-screen` lands: D2, then D1, then D3.

## Open Questions

None blocking.
