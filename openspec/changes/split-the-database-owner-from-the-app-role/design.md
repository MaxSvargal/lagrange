## Context

Read from the tree on the base `main`:

- `Release.Database.roles/2` creates the application role
  (`bootstrap: false`) and the database with that role as owner;
  `own/2` loops `pg_tables WHERE schemaname = 'public'` handing tables
  and sequences to the application role; `verify/1` fails when any
  public relation is not owned by the credential.
- `Release.migrate/0` and `mix lagrange.migrate` run the layered
  migrations (`Lagrange.Platform.Migrations.migrate/3`, then
  `RowLevelSecurity.apply/1`) as the repo's own credential.
- `fit-the-test-kits-to-a-products-roles-and-members` design D2 already
  has `lagrange.db.roles` create both roles and `lagrange.db.own` keep
  ownership with the owner and run a grant step, for the test template.
  It is a draft.
- `platform_db.yml` (host) already creates `<app>_migrator`, owns the
  schema with it, grants DML to the app and system roles and sets
  default privileges.
- `LagrangeTestKit.Database.open/3` returns `{:named, url}` for
  `DATABASE_URL` or `LAGRANGE_DB_HOST` and never lists that server.
  `reap/1` works on the kit's own container only. Under
  `GATEHOUSE_HERMETIC` the named server is ignored (`testing/FR-1107`).
  `Lagrange.Hosting.Suite.DatabaseSweeper` sweeps sandbox databases by
  run mark, not a product's test databases.

## Goals / Non-Goals

**Goals:** a developer or CI run gets the owner/app split the host
already has; a shared test server stops collecting forgotten databases
and exhausted connections silently.

**Non-Goals:** see the proposal.

## Decisions

**D1. One config key names the owner.** `config :lagrange_kernel,
:db_owner, username:, password:` beside the repo's own `:username`. Mix
tasks read it through the kernel's Config module. The release reads the
deployed host's migrator credential from its `DATABASE_URL` as today and
needs no new variable (a new `LAGRANGE_*` read would need an
extension's `config_keys` row, `platform/FR-228`). Absent, every
function behaves as on the base.

**D2. One grant function, shared.** `Release.Database.grant(owner_conn,
database, app)` runs in one transaction under
`pg_advisory_xact_lock(hashtext(database))`: `GRANT CONNECT`, schema
`USAGE`, `SELECT, INSERT, UPDATE, DELETE` on all tables, `USAGE,
SELECT` on all sequences, and `ALTER DEFAULT PRIVILEGES FOR ROLE owner`
for both. The lock key comes from the database name so two products on
one server do not wait on each other (RESHER uses a constant). A product
whose grants differ names `grants: {Module, :function}`, as
`fit-the-test-kits-to-a-products-roles-and-members` D2 says; this change
adds the function that change calls, so the two share one
implementation. Whichever lands first owns it; the other reuses it.
Alternative: only default privileges. Rejected: they miss objects a
different role made before the owner was named, and `GRANT ... ON ALL`
repairs those on every run.

**D3. Ownership moves to the owner once.** With an owner named,
`db.own` transfers relations, sequences, routines and types that are not
extension members to the owner (a database created by the superuser
before the roles existed is the case, as in RESHER's
`transfer_ownership_sql`), then runs D2. `db.roles` creates the
database with the owner as its owner, so `REVOKE CONNECT ... FROM
PUBLIC` is effective, as the existing read-back already checks.

**D4. Migrations run as the owner, one layer at a time.** `mix
lagrange.migrate` and `Release.migrate/0` replace the repo's credential
with the owner's for the run and restore it after, then call D2.
`Platform.Migrations.migrate/3` already walks the layers; D2 runs after
the last. Alternative: a `lagrange.db.as_owner <task>` wrapper like
RESHER's. Rejected for the platform: only `migrate`, `create`, `drop`
and `rollback` need the owner, and the platform owns those four; a
wrapper stays the product's escape hatch for its own tasks.

**D5. `verify/1` reads the split from the application role.** With an
owner named, it fails when the credential owns any public relation, is a
superuser, or holds `CREATEDB`, `CREATEROLE` or `BYPASSRLS`, when
`PUBLIC` holds `CONNECT`, or when any relation lacks DML for it. Without
an owner it checks what it checks today. The check is the security
proof: a role that owns a table can switch row-level security off.

**D6. Schema.** `keep-platform-tables-apart-from-a-products` makes
ownership and grant loops take a schema. D2 and D3 take the same
`schema` argument, defaulting to `public`, so the two compose in either
order.

**D7. Shared server: a pure plan and a thin task.**
`LagrangeTestKit.Database.plan(databases, live, current, opts)` returns
`keep` for the current database, a live tree's database and its
partitions, and a database a product marks with `keep_when:` that has
connections; `busy` for connections with no live tree; `orphan` for the
rest. Only names under the product's `prefix:` are planned.
`mix lagrange.test.db [--prune]` lists with connection counts, and with
`--prune` drops orphans without `FORCE`, so a connection opened after the
list cancels the drop. The product supplies the naming rule as a
function (`name_for: {Module, :function}`), because the database name
is the product's (RESHER derives it from the worktree path). The
default live set is `git worktree list`. Alternative: reap by OS pid as
for the container. Rejected: a database on a server the machine does not
own has no pid to test.

**D8. Connections checked before the run.** `Database.preflight(stats,
pool, margin)` is pure: free = `max_connections` minus reserved minus
used; it fails when free < pool + margin, naming the four numbers and the
two ways out. `Database.server_stats/1` reads them with one query. The
test helper calls it only for a named server; the kit's own container
has `max_connections=1000`. `margin` defaults to the connections a full
suite holds beyond its pool, measured by this change's task 3.2 and
recorded where the repo records measurements.

## Risks / Trade-offs

- [A product with tables owned by the application role turns the split on]
  -> D3 moves them; `verify/1` names any left. A rollback is unsetting
  the key and running `db.own`.
- [`mix lagrange.test.db --prune` drops a person's database] -> only
  orphans with no connection and no live tree; no `FORCE`; documented as
  run by a person.
- [Overlap with `fit-the-test-kits-to-a-products-roles-and-members`] ->
  D2 states which change owns the function; the first to land wins.
