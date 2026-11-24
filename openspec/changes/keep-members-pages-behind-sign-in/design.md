## Context

- `LagrangeGen.Plan` pages are merged by `path`; `page_render/2` reads a
  page's `render`. `accounts?/1` is true for organizations, the
  accounts item, subscriptions, or an account-scoped or following
  entity.
- `LagrangeGen.Accounts.edits/2` adds `plug :who` to the browser
  pipeline and the auth routes; `MyAppWeb.Who.from_conn/1` tells a
  signed-in person from a visitor.
- `LagrangeGen.Base` fills `MY_APP_PATHS` in the generated
  `pages_test.exs`.

## Decisions

### D1. The plan says it, the router enforces it

`Plan.members_pages/1` returns the paths with `"access" => "members"`.
The accounts wiring adds a `:members` pipeline whose plug redirects to
`/sign-in` when `conn.assigns.who.user` is nil, keeping the requested
local path in the session as `return_to`, and moves each members'
route into a scope piped through it. A live members' page gets the same
check as an `on_mount` hook in its `live_session`. No page template
changes.

### D2. Sign-in returns to the kept page

The generated `AuthController` redirects after sign-in to the session's
`return_to` when it is a local path (`/` and not `//`), and deletes it;
otherwise to `/`, as today.

### D3. The pages test reads the plan

`Base` fills `MY_APP_PATHS` with `{path, expected}` pairs: `expected` is
`/sign-in` for a members' page and the path otherwise, and the test
asserts `assert_path(expected)`. `platform/FR-241/S1` is decided over
the rendered router and the rendered `@paths`; the rendered test runs in
a generated application once the runner of `platform/FR-233` exists
(SCR-001).

## Reuse record

- `MyAppWeb.Who.from_conn/1` and the `:who` assign: the check reads them.
- `LagrangeGen.Backend.wire/2` edits for the router insertions.
- `LagrangeGen.Base` template filling for the pages test.
- Considered and not used: `AshAuthentication.Phoenix.LiveSession`'s
  `on_mount` for required users. The generated application signs in
  through its own `AuthController` and `Who`, not the AshAuthentication
  Phoenix routes, so the hook would read a different assign.

## Enforcement

- `platform/FR-240`:
  `packages/lagrange_gen/test/lagrange_gen/members_pages_test.exs`,
  over a rendered fixture application with accounts and one members'
  page in each render.
- `platform/FR-241`: the same file, asserting the rendered
  `pages_test.exs` and running it in the fixture application.

## Risks / Trade-offs

- [Route order] a members' scope must sit after the auth routes, so
  `/sign-in` is never behind sign-in; S2 of `platform/FR-240` guards it.

## Migration Plan

D1 to D3 in order. A plan with no `access` key generates what it does
today.

## Open Questions

None.
