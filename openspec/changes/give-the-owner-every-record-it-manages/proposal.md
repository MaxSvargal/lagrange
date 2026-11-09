## Why

The owner area of a generated application (`mix
lagrange_gen.gen.owner_area`: `/owner` behind `ADMIN_PASSWORD` and the
`:owner` pipeline) holds only the pages items bring: accounts
(`LagrangeGen.Accounts.owner_area/2`), subscribers
(`LagrangeGen.Subscriptions`) and contact messages. A plan entity has
no owner page at all.

The owner of a booking site, a shop or a class schedule runs the
business on the rows other people wrote: they cancel a booking, mark an
order shipped, remove a spam entry. Today every generated page shows a
visitor or account its own rows only, so the owner cannot see, let
alone change, what their customers did, and the developer writes the
same list-and-act page by hand for every entity.

## What Changes

- **An owner page for every entity the plan gives the owner
  (`platform/FR-242`).** A plan entity with `"owner_page": true` gets
  `/owner/<table>` in the owner area, linked from `/owner`: it lists
  every row of the entity, whoever wrote it, and offers each of the
  plan's update and delete operations on it, each acting on the server.
  The page is a screen (`use LagrangeWeb.Screen`), as
  `draw-every-record-page-as-a-screen` makes every record page.

## Non-Goals

- Detecting a page script that hides a row without telling the server.
  That check reads a product's design scripts and belongs to the product
  that draws them.
- Owner pages for item resources (accounts, subscribers, messages):
  they have theirs.
- Roles inside the owner area. It is one password today; an owner area
  with people is a separate change.

## Metric

- Plan entities an owner can list and act on across all owners: 0
  today; target every entity marked `owner_page`.

## Risks and decided questions

- **Q1. How does the owner area pass the resource's policies?**
  Decided: the owner area acts with an `owner_area` actor, and the
  generator adds one bypass policy for it to each entity marked
  `owner_page`. The bypass is declared on the resource, visible in its
  DSL, and reachable only through the `:owner` pipeline.
- **Q2. Organization-scoped entities?** Decided: the page lists one
  organization at a time, chosen on the page, because an
  attribute-multitenant read needs a tenant. Visitor-, account- and
  public-scoped entities are listed whole.
- **Q3. Which operations does the page offer?** Decided: the plan's
  `update` and `delete` operations on that entity, with their inputs; no
  create, since the owner acts on what others wrote.
- Risk: a plan marks an entity whose rows hold personal data. The owner
  area is already the owner's view of accounts; the page shows the
  entity's fields as the record page does.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-242`.

## Impact

- `packages/lagrange_gen/lib/lagrange_gen/plan.ex`: the `owner_page` key.
- `packages/lagrange_gen/lib/lagrange_gen/resources.ex`: the owner-area
  bypass on marked entities.
- A new `LagrangeGen.OwnerPages` writing one screen module per marked
  entity, its route under the `:owner` pipeline and its link on
  `/owner`, applied by `gen.plan` and `gen.owner_area`.

## Consumers

- Axonn: its planner can mark entities; generated applications get the
  page. No call changes.
- Reelsberry, RESHER: none.
