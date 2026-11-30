## Context

`LagrangeTestKit.Database.open/3` names a template from the files that
define it and `role:` (`testing/FR-921`) and clones a run database from
it. `Lagrange.Platform.Release.Template.build/3` builds it with `mix do
lagrange.db.roles + lagrange.migrate + lagrange.db.own`, with
`LAGRANGE_TEST_DB_USER` set to the one role: the roles task creates it,
migrations run as it, and `db.own` makes it the owner of every table and
sequence, because test cleanup's `TRUNCATE ... RESTART IDENTITY` needs
ownership of the sequences (`mix lagrange.db.own` moduledoc). The web
kit's routes suite signs in through a `signed_in:` tag the product's case
acts on; `make-the-test-kits-catch-a-products-faults` (approved) adds
`sign_in_as: {Module, :function}` taking a conn and a role, and an
`owner_role:` for the row-level security helper.

## Goals / Non-Goals

**Goals:**
- A product's suite runs under the same ownership as production.
- One sign-in function per product, used by every kit that signs in.

**Non-Goals:**
- Changing the one-role path.

## Decisions

**D1. `roles: [owner: o, app: a]` beside `role:`.** `start/1` and
`Database.open/3` take `roles:`, read also from `config
:lagrange_test_kit, LagrangeTestKit.Database, roles: [...]` through the
kit's config reader. `role:` alone means `owner == app`, which is
today's build. `template_name/2` hashes both names, so `testing/FR-921`'s
rule holds for each. The kit's `owner_role:` of the row-level security
helper defaults to `roles[:owner]`, so a product says it once.

**D2. The build runs migrations as the owner and grants to the app.**
`Template.build/3` passes `LAGRANGE_TEST_DB_OWNER` and
`LAGRANGE_TEST_DB_USER`. `lagrange.db.roles` creates both (the owner
with `LOGIN`, since migrations connect as it); `lagrange.migrate` runs
as the owner; `lagrange.db.own` keeps ownership with the owner and, when
the two differ, runs the product's grant step: `GRANT SELECT, INSERT,
UPDATE, DELETE` on tables, `USAGE, SELECT` on sequences and `ALTER
DEFAULT PRIVILEGES FOR ROLE owner` to the app role. A product whose
production grants differ names a grant function in the same config
(`grants: {Module, :function}`), and the build calls it instead. This is
what RESHER's `ResherDb.Roles` does today, extracted.

**D3. Cleanup runs as the owner.** The kit's cleanup `TRUNCATE ...
RESTART IDENTITY` needs sequence ownership, so with two roles it opens
its connection as the owner. Sandbox tests are unchanged: they roll
back their transaction as the app role. Alternative: grant the app role
ownership of sequences only. Rejected: an `ALTER SEQUENCE` the app
could then run is a privilege production does not give.

**D4. `Lagrange.TestKit.SignIn`.** `sign_in(conn, member, opts \\ [])`
returns a conn with `Phoenix.ConnTest.init_test_session/2` holding what
a completed sign-in leaves. By default that is the platform accounts'
session: an AshAuthentication token for the member's user stored under
the strategy's session key (`AshAuthentication.Plug.Helpers`) and the
tenant key the accounts' `Members` plug reads. The tenant is the
member's membership's tenant, or `opts[:tenant]`; none fails before any
request. A product names `config :lagrange_test_kit_web, sign_in:
{Module, :function}` and the helper calls `function.(conn, member)`
instead. `live_as(conn, member, path, opts)` signs in and calls
`Phoenix.LiveViewTest.live/2`. `sign_in_as:` of the routes suite and
journeys takes the product's `sign_in:` function as its default, called
with the conn and the role. When the product names neither, the routes
suite emits the `signed_in:` tag and a journey's actor is only recorded,
as before; the platform accounts' sign-in given a role raises naming the
option to set.
Alternative: post the sign-in form, as `LagrangeAdminWeb.OperatorFixtures`
does for operators. Rejected for members: it ties every LiveView test
to the form's fields and its rate limiter, and the form has its own
tests.

Enforcement: `testing/FR-1182` S1 to S3 in `lagrange_test_kit`'s suite
against the kit's Docker Postgres; `testing/FR-1183` S1 to S3 in
`lagrange_test_kit_web`'s suite over its fixture web app.

### Reuse record

- `LagrangeTestKit.Database.open/3` and `template_name/2`: extended (D1).
- `Lagrange.Platform.Release.Template.build/3`, `mix lagrange.db.roles`,
  `mix lagrange.db.own`, `Lagrange.Platform.Release.Database`: extended
  (D2, D3).
- RESHER's `ResherDb.Roles` (`config/test.exs`) and
  `ResherWeb.ConnCase.sign_in/2`: extracted as D2 and D4.
- `AshAuthentication.Plug.Helpers` and `Phoenix.ConnTest.init_test_session/2`:
  adopted (D4).
- `LagrangeAdminWeb.OperatorFixtures.sign_in/3`: read; it signs operators
  in through the form, rejected for members (D4).
- `sign_in_as:` of `make-the-test-kits-catch-a-products-faults`: reused as
  the one hook (D4).

## Risks / Trade-offs

- [The default session shape drifts from what sign-in writes] → S1
  mounts a LiveView behind the real `on_mount` sign-in hook, so a
  drift fails it.
- [Templates multiply with role pairs] → the existing three-day reaping
  of unused templates covers them.

## Migration Plan

Lagrange first; nothing changes for a product that sets only `role:`.
A product names `roles:` and, if its grants differ, `grants:`, then
drops its own case glue. Rollback is a revert.
