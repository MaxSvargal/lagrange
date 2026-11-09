## Why

A product that draws its own pages (Axonn materializes a designer's
pages into `lib/<app>_web/components/design/` and composes
`controllers/page_html/*.heex` from them) then runs `lagrange_gen` to
add the backend. The generator should add what it owns and leave what
someone else drew. Today `LagrangeGen.Accounts.wire/3` rewrites drawn
templates in three ways:

- `gated/4` inserts `:if={...Roles.allowed?(@who, :slug)}` into every
  `<form phx-submit="slug">` of every `components/design/*.heex`
  template, and adds `who={@who}` to every design component call in
  `controllers/page_html/*.heex`.
- `edits/2` inserts the account bar before `{@inner_content}` in
  `components/layouts/app.html.heex`, whoever wrote the layout.

The drawn page then differs from what was drawn: an account bar the
designer did not place, forms that vanish for some roles in a layout
built around them, and attributes a design component does not declare.
When the drawing is replaced, the edit is lost silently, and when the
generator runs again it edits the new drawing. The person who drew the
page cannot predict it, and whoever maintains the page has two authors
to reconcile.

## What Changes

- **The generator edits no template it did not write
  (`platform/FR-232`).** It edits a template only when it wrote it: a
  template it created, or an element it marked `data-generated`. For a
  drawn template it writes nothing and reports, as an Igniter notice,
  each edit it would have made: the role check a form needs, the `who`
  a component needs, the account bar the layout lacks, each with the
  one line to place. The account bar becomes a component of its own
  (`<MyAppWeb.AccountBar.bar who={@who} />`) so the line is one line.
  The server still refuses an operation a role may not run, through the
  role matrix's policies, so access does not depend on the drawing.

## Non-Goals

- Changing the role matrix or the policies. A refused operation is
  refused on the server as today; only hiding the form moves to the
  drawing's author.
- Templates the generator writes: generated pages, forms, record pages
  and the base layout keep their edits, since the generator owns them.
- Telling a drawn page apart from a hand-edited generated one by
  content. Ownership is by marker and by path, not by guess.

## Metric

- Templates under `components/design/` or composed page templates that
  the accounts wiring edits: every one with a scoped form or a design
  component call today; target 0.

## Risks and decided questions

- **Q1. How does the generator know it wrote a template?** Decided: the
  base layout carries `data-generated="layout"` on its root element (it
  carries no marker today), a page template it created carries
  `data-generated` on its root, and a path under `components/design/`
  is never its own. Other templates are drawn.
- **Q2. Does a drawn application lose the account bar?** Decided: it
  gets the component and a notice with the line to place, and sign-in,
  sign-up and sign-out keep working at their addresses. Rewriting the
  layout would put the bar where nobody drew it.
- **Q3. Is a role-check notice enough for access?** Yes. The policy
  refuses the operation on the server (`MyApp.Accounts.Roles` checks);
  hiding the form is the page's courtesy, not the guard.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-232`.

## Impact

- `packages/lagrange_gen/lib/lagrange_gen/accounts.ex`: `gated/4` and
  the layout edit of `edits/2` act only on owned templates and return
  notices for drawn ones.
- `packages/lagrange_gen/lib/lagrange_gen/accounts/sources.ex`: the bar
  as a component module.
- `packages/lagrange_gen/priv/base/lib/__app___web/components/layouts/app.html.heex`:
  the `data-generated="layout"` marker.
- `packages/lagrange_gen/lib/lagrange_gen/accounts/igniter.ex`: prints
  the notices.

## Consumers

- Axonn: its materialized designs stop being edited by the accounts
  wiring; its coding agent places the reported lines. This changes what
  Axonn's generated applications look like until it does; the owner
  decides the order.
- Reelsberry, RESHER: none.
