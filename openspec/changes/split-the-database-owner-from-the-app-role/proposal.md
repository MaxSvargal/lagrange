## Why

Two things a product builds for itself today belong to the platform.

**The owner role.** `mix lagrange.db.roles` creates one application
role and the database, and `mix lagrange.db.own` then hands every table
to that same role (`Lagrange.Platform.Release.Database.own/2`). The
application therefore owns its tables: row-level security does not bind
an owner unless forced, `ALTER TABLE` is open to the running app, and
`Release.verify/0` demands exactly that ownership. RESHER wants the
opposite and carries it itself: `tools/db/roles.ex` creates an `owner`
role that owns the database and runs migrations and an `app` role with
only `SELECT, INSERT, UPDATE, DELETE` and sequence `USAGE, SELECT`,
re-grants after migrating, sets `ALTER DEFAULT PRIVILEGES` for tables
created later, serializes concurrent grants under an advisory lock, and
`tools/mix/tasks/resher.db.as_owner.ex` runs `ecto.create`, `migrate`
and `rollback` as the owner, one platform layer at a time.

The deployed host already has this split (the `<app>_migrator` role in
`platform_db.yml`, read by the release setup units). The Mix and release
paths a developer and CI use do not.

**A shared Postgres server.** `LagrangeTestKit.Database` knows two
shapes: a container per machine whose databases it reaps by the OS pid in
their names (`dead_run_databases/2`, `stale_templates/3`), and a named
server (`DATABASE_URL`, `LAGRANGE_DB_HOST`) it uses as it is
(`testing/FR-063/S3`; `testing/FR-1104` only adds template cloning). A
product whose suites run on a server it does not own (RESHER, one
database per worktree) gets no cleanup of forgotten databases and no
warning that the server has too few free connections for the run.
RESHER's `tools/gates/test_db.ex` and `mix resher.test.db` decide each
prefixed database as keep, busy or orphan and check free connections
before a run.

## What Changes

- A product may name an owner role for its repo
  (`config :lagrange_kernel, :db_owner, username: ..., password: ...`).
  `mix lagrange.db.roles` then creates the owner (login, `CREATEDB`, no
  superuser, no `BYPASSRLS`) and the application role (no `CREATEDB`, no
  `CREATEROLE`, no `BYPASSRLS`), and makes the owner own the database.
  `mix lagrange.migrate`, `mix lagrange.db.own` and the release's
  `migrate/0` connect as the owner. After migrating, the application
  role holds DML on every table and sequence, existing and future, under
  an advisory lock, and never owns one. `Release.verify/0` reads the
  split back from the application role's side.
- Unset, nothing changes: one role, as today.
- A suite on a named server can list the databases under a product's
  prefix, decide each as keep, busy or orphan, and drop only orphans on
  request (`mix lagrange.test.db`).
- A suite on a named server checks, before any test, that the server has
  the connections the run needs, and stops with the numbers when it does
  not.

## Non-Goals

- Roles beyond owner and application (an admin or read-only role).
- The test template's two roles and its cleanup as the owner: that is
  `testing/FR-1182`, in `fit-the-test-kits-to-a-products-roles-and-members`.
  This change defines the grant step that change calls (design D2) and
  everything outside the test template.
- The deployed host's migrator role: `platform_db.yml` already does it.
- Moving platform tables into a schema:
  `keep-platform-tables-apart-from-a-products` (design D6 here).
- Deleting a database that has connections, or a name outside the
  product's prefix, on any flag.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-254`, an owner role apart from the
  application role for a product's repo.
- `testing`: adds `testing/FR-1254` (forgotten databases on a shared
  server) and `testing/FR-1255` (connections checked before a run).

## Impact

- `lagrange_kernel`: `Lagrange.Platform.Release.Database` (`roles/2`,
  `own/2`, new `grant/3`, `verify/1`), `Lagrange.Platform.Release`
  (`roles/0`, `own/0`, `migrate/0`), `mix lagrange.db.roles`,
  `mix lagrange.db.own`, `mix lagrange.migrate`, its Config module.
- `lagrange_test_kit`: `LagrangeTestKit.Database` (named-server plan and
  connection stats), a `mix lagrange.test.db` task.

## Security

Role privileges decide whether row-level security (tenant isolation)
binds the running application. Whether the platform may change who owns
the tables and what the application role may do is a security decision,
so approval of this change is the person's, not an agent's. The change
only narrows the application role when an owner is named; it widens
nothing.

## Consumers

- RESHER: `tools/db/roles.ex`, `tools/mix/tasks/resher.db.roles.ex` and
  `resher.db.as_owner.ex` give way to the platform's tasks and config;
  `tools/gates/test_db.ex` and `resher.test.db` keep only the product's
  database-name rule, which they pass to the kit (design D4).
- Axonn and Reelsberry: they name no owner and keep one role.

Cost: one config key, one grant function, one planning function, one
Mix task.
Escape hatch: leave `:db_owner` unset; do not run `mix lagrange.test.db`.
