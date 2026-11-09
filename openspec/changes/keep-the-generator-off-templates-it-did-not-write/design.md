## Context

- `LagrangeGen.Accounts.wire/3` runs `gated/4` on every wire: over
  paths under `lib/<app>_web/components/design/` ending `.heex` it adds
  the role `:if` to scoped forms; over `controllers/page_html/*.heex`
  it adds `who={@who}` to design component calls and the role `:if` to
  generated form calls.
- `edits/2` inserts `Sources.nav/1` before `{@inner_content}` in the
  app layout, keyed by `data-generated="account"`.
- The base layout comes from `priv/base`; it carries no marker.
- `LagrangeGen.Accounts.Igniter.wire/3` already adds notices.

## Decisions

### D1. Ownership by path and marker

`LagrangeGen.owned_template?(path, source)` is false under
`components/design/`, and otherwise true when the template's first
element carries `data-generated`. `gated/4` and the layout edit run
only on owned templates.

### D2. A drawn template gets a notice, not an edit

For each edit skipped by D1, the wire collects `{path, line}`: the
`:if` for a form with its slug, `who={@who}` for a component call, the
bar component call for a layout. The Igniter wrapper prints them as one
notice, grouped by path. The plain wire (`wire/3` on a file map, used
by a materializer) returns them under a reserved key the caller reads.

### D3. The account bar is a component

`Sources.nav/1` becomes `MyAppWeb.AccountBar` with `bar/1` taking
`who`, and the owned layout's insertion becomes one call of it.

## Reuse record

- `LagrangeGen.Accounts.gated/4` and `edits/2`: narrowed, not replaced.
- `Igniter.add_notice/2` through `LagrangeGen.Accounts.Igniter`.
- The `data-generated` marker the generator already writes on its own
  elements (`Mounts`, `Forms`, `Lists`).
- Considered and not used: a list of files the generator wrote, kept in
  `.lagrange/`. A marker travels with the file and survives a copy; a
  list goes stale.

## Enforcement

- `platform/FR-232`:
  `packages/lagrange_gen/test/lagrange_gen/accounts_test.exs`, over
  `LagrangeGen.Accounts.wire/3` with the drawn-application file map the
  test already builds (`components/design/home.html.heex`), and the
  accounts goldens for the owned case.

## Risks / Trade-offs

- [Drawn applications lose the automatic bar and hidden forms] until
  their author places the reported lines; access is unchanged because
  the policies refuse on the server.

## Migration Plan

D3, then D1 with the base layout marker, then D2. An application whose
layout came from the base before the marker gets the marker through
`mix lagrange.upgrade` when its layout is otherwise unedited.

## Open Questions

None blocking.
