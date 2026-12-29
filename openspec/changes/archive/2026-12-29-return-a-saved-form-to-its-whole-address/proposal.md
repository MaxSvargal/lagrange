## Why

A generated `plain` page answers a posted form with a redirect back to
the page it came from (`LagrangeGen.PageController`). The address it
returns to is `back_to(params)`: the page's entry in `@paths`, a record
page's path, or `/`. The form carries the page as a bare path in its
hidden `_page` input (`LagrangeGen.Forms.hidden(:site)`), so the query
is gone before the controller sees it.

Generated lists put their state in the query: search, sort and page
(`LagrangeGen.Lists`). A person who searched a list, went to page 3 and
added or changed a row lands back on the unfiltered first page, and on a
refused submission they also lose the place where the error is shown.
The live render keeps the address because the submission never leaves
the socket; the plain render is the one that loses it.

## What Changes

- **A plain form returns to the address it was sent from
  (`platform/FR-239`).** The generated plain form carries the page's
  whole local address, path and query, in a hidden `_return` input. The
  controller redirects to it, saved or refused, when it is a local
  address of a page the application serves; otherwise it falls back to
  today's `back_to/1`.

## Non-Goals

- Changing the live render. It already keeps the address; S2 guards
  that it stays so.
- Scrolling to the form after the redirect. A fragment is a product's
  choice of page design.
- Returning to an address on another host, or to one the application
  does not serve. Those fall back, so the redirect cannot be used to send
  a person elsewhere.

## Metric

- Plain-render submissions from a list with a query that land on the
  same address: 0 today; target all.

## Risks and decided questions

- **Q1. A new input or the existing `_page`?** Decided: a new
  `_return`, next to `_page`. `_page` keys `@paths` and the probe and
  existing forms send it; changing its meaning would break forms already
  generated. `_return` is added to the carried inputs the dispatcher
  ignores (`@carried` in `LagrangeGen.Operations`).
- **Q2. Which addresses are accepted?** Decided: a string starting with
  a single `/`, whose path part is a key of `@paths` or matches the
  record page pattern `back_to/1` already accepts. Anything else falls
  back.
- Risk: forms generated before this change send no `_return`; they keep
  today's behaviour.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-239`.

## Impact

- `packages/lagrange_gen/lib/lagrange_gen/page_controller.ex`:
  `back_to/1` reads `_return`; `page/2` assigns the current address.
- `packages/lagrange_gen/lib/lagrange_gen/forms.ex`: `hidden(:site)`
  adds `_return`.
- `packages/lagrange_gen/lib/lagrange_gen/operations.ex`: `@carried`
  gains `_return`.
- The page goldens under `packages/lagrange_gen/test/golden/`.

## Consumers

- Axonn: generated applications it builds; no call changes.
- Reelsberry, RESHER: none.
