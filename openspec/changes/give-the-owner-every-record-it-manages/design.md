## Context

- `mix lagrange_gen.gen.owner_area` writes `OwnerController`,
  `OwnerHTML` with a `<ul class="owner-pages">` list, the `:owner`
  pipeline behind `ADMIN_PASSWORD`, and its test. Items insert a link
  into that list and routes under the pipeline
  (`LagrangeGen.Accounts.owner_area/2`, `LagrangeGen.Subscriptions`).
- `LagrangeGen.RecordPages` writes a LiveView per entity marked
  `record_page`; each action it offers runs on the server through the
  resource's policies. `LagrangeWeb.Screen` and the draft that would
  have drawn record pages with it were removed by
  `remove-the-record-screen`, and `move-the-pages-out-of-the-platform`
  proposes that the products own their record pages.

## Decisions

### D1. One more page per marked entity

`LagrangeGen.OwnerPages.files/3` writes
`lib/<app>_web/owner/<table>_live.ex`, a LiveView that lists the rows
and offers the plan's update and delete actions on each, the way
`LagrangeGen.RecordPages` writes a record page, with a `live` route
under the `:owner` pipeline's live session and the link in
`OwnerHTML`, through the same `Backend.wire/2` insertions the items
use.

### D2. The owner-area actor

The `:owner` pipeline and its live session assign
`%{owner_area: true}` as the page's actor. Each marked resource gets
`bypass actor_attribute_equals(:owner_area, true) do authorize_if
always() end` in its policies. No other actor can carry the attribute:
the `Who` struct has no such field.

### D3. Organization-scoped entities by tenant

For an organization-scoped entity the page's mount takes an
`organization` parameter, lists organizations for the owner to pick
from, and passes the chosen one as the tenant.

## Reuse record

- `LagrangeGen.RecordPages`: the shape of a generated LiveView over one
  entity, its actions and their authorization.
- The `:owner` pipeline and the owner-pages list from `gen.owner_area`.
- `LagrangeGen.Backend.wire/2` insertions, as the items use them.
- Considered and not used: a controller and template pair like
  `OwnerAccountsController`. It would be a second page shape next to
  the LiveViews the generator writes.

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

D2, then D1, then D3. If `move-the-pages-out-of-the-platform` moves
record pages into the products first, this change moves with them.

## Open Questions

None blocking.
