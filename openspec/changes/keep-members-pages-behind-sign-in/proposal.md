## Why

A generated application with accounts has sign-in, sign-up and the
`MyAppWeb.Who` plug, but every page it serves is open to anyone. The
plan has no way to say that a page is for signed-in members
(`LagrangeGen.Plan`: a page carries `path` and `render`, nothing about
who may open it), so the generator cannot route one behind sign-in.

What happens instead is worse for the person than a redirect. A
signed-out visitor who opens a members' dashboard sees an empty page or
a page of someone's forms with nothing to act on, and every write is
refused by the resource policies without telling them why. The
developer who wanted the page closed writes a plug by hand, and the
generated pages test (`priv/base/test/pages_test.exs`), which expects
every page at its own address, then fails on the page they closed.

## What Changes

- **A plan page may be for members (`platform/FR-240`).** A page entry
  takes `"access": "members"`; the default stays public. A members' page
  is served behind sign-in: a signed-out visitor is redirected to
  `/sign-in`, and after signing in returns to the page. Sign-in,
  sign-up and public pages stay open. A plan with a members' page has
  accounts.
- **The pages test expects it (`platform/FR-241`).** The generated pages
  test expects a signed-out visitor at a members' page to land on
  `/sign-in`, and every other page at its own address.

## Non-Goals

- Roles per page. Which role may run which operation is the role
  matrix's (`lib/<app>/accounts/roles.ex`); a page closed to a role is a
  later change if a product asks.
- Hiding links to members' pages from signed-out visitors. The layout
  is the application's; the redirect is enough to keep the person on a
  path that works.
- Organization pages. They already require a membership through their
  own controllers.

## Metric

- Plan pages that can be marked for members: 0 today; target every page.
- Generated applications whose pages test fails after a page is closed
  by hand: every one today; target 0 for plan-marked pages.

## Risks and decided questions

- **Q1. The key's name and values?** Decided: `"access"` with
  `"public"` (default) or `"members"`, so a later value (a role) fits
  the same key.
- **Q2. A members' page in a plan without accounts?** Decided: the page
  makes the plan have accounts (`LagrangeGen.Plan.accounts?/1`), as an
  account-scoped entity does today. Refusing the plan would stop a
  person over a gap the generator can fill.
- **Q3. Where does the person land after signing in?** Decided: on the
  members' page they asked for, through a `return_to` kept in the
  session, accepted only for a local path.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-240` and `platform/FR-241`.

## Impact

- `packages/lagrange_gen/lib/lagrange_gen/plan.ex`: the `access` key,
  `members_pages/1`, and `accounts?/1`.
- `packages/lagrange_gen/lib/lagrange_gen/accounts.ex` and
  `accounts/sources.ex`: a `:members` pipeline and a LiveView
  `on_mount` hook, and the members' routes inside them.
- `packages/lagrange_gen/priv/templates/accounts/auth_controller.ex`:
  return to the kept page after sign-in.
- `packages/lagrange_gen/lib/lagrange_gen/base.ex` and
  `priv/base/test/pages_test.exs`: the expected address per page.

## Consumers

- Axonn: its planner can mark members' pages; generated applications it
  builds get the redirect. No call changes.
- Reelsberry, RESHER: none.
