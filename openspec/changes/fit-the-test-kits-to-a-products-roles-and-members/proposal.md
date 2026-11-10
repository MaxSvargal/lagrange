## Why

Two gaps stop a product from running its suite on the test kits as it
runs in production. The test database template knows one role
(`testing/FR-921`): it hands every table to the role the suite connects
as. A product whose tables belong to an owner role while the
application connects as another (RESHER: `resher_owner` and
`resher_app`, `config/test.exs`) then tests with an application role
that owns its tables, so row-level security does not bind it and a
grant it lacks in production goes unnoticed. And signing a member in
for a LiveView test is glue each product writes again (RESHER:
`test/support/conn_case.ex`, `sign_in/2`); the kit has a sign-in option
(`testing/FR-036`, `verification/FR-060`) but no helper behind it.

## What Changes

- The template takes a product's roles as config: an owner role that
  runs the migrations and keeps the tables, and an application role
  that gets the grants the product's role setup gives it. The suite
  connects as the application role. The template's name changes with
  either role.
- With only today's one role, the template is built as today.
- `lagrange_test_kit_web` gains a sign-in helper: given a conn and a
  member, it returns a conn signed in as that member in that member's
  tenant, ready for a LiveView mount, through the platform's accounts
  by default or through a function the product names once. The same
  function serves `sign_in_as:` of the routes suite and journeys.

## Non-Goals

- Roles beyond owner and application (an admin or read-only role).
- Signing in through the sign-in form. The helper writes the session as
  a successful sign-in would; the form keeps its own tests.
- The row-level security helper's modes; `make-the-test-kits-catch-a-products-faults`
  owns them and reads the same owner role.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1182` (the template holds a product's
  owner and application roles) and `testing/FR-1183` (a member is
  signed in for a LiveView test by one helper).

## Impact

- `lagrange_test_kit`: `LagrangeTestKit.Database` and `start/1` take
  `roles:`; the template's name covers both roles.
- `lagrange_kernel`: `Lagrange.Platform.Release.Template.build/3`,
  `mix lagrange.db.roles` and `mix lagrange.db.own` take an owner role
  apart from the application role.
- `lagrange_test_kit_web`: `Lagrange.TestKit.SignIn` with `sign_in/3`
  and `live_as/4`, its option in the kit's config, and its use by
  `sign_in_as:`.

## Consumers

- RESHER: `config/test.exs` (`ResherDb.Roles`, owner `resher_owner`)
  and `test/support/conn_case.ex` (`sign_in/2`); both are dropped for
  the kit's config and helper.
- Axonn and Reelsberry: they keep one role and get the sign-in helper
  through the platform's accounts in place of their own case glue.

Cost: one `roles:` option and its config key; one helper module with
two functions and one option.
Escape hatch: keep `role:` alone; sign in through the product's own
function, which the helper calls.
