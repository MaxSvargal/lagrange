## Context

Every persisted platform resource takes its repo from the
`Lagrange.Resource.PlatformRepo` fragment, which sets `repo(...)` in
the resource's `postgres` section from `config :lagrange_kernel, :repo`.
Table names are literal (`table("users")`, `table("tenants")`, ...), and
everything lands in `public`. `Lagrange.Platform.Release.Database`
hands ownership over with loops on `pg_tables WHERE schemaname =
'public'`, and the test kit's cleanup and isolation helpers read
`public` too. See proposal.md, Why, for the collision.

## Goals / Non-Goals

**Goals:**
- One setting moves every platform table out of the product's way.
- An unset setting is today's database, byte for byte.

**Non-Goals:**
- Moving an existing product's platform tables between schemas.

## Decisions

**D1. A Postgres schema, not a name prefix.** AshPostgres takes a
`schema` in the `postgres` section, and its migration generator and
queries qualify every table, index and foreign key with it. A prefix
would rename every table, index, constraint and row-level security
policy, push long names past Postgres' 63-byte identifier limit, and
rewrite every existing migration. The schema leaves names, snapshots and
migrations as they are and qualifies them at run time. Alternative: a
prefix through a table-name function in each resource. Rejected for the
reasons above and because a reader no longer sees the table's name in
its resource.

**D2. The fragment sets the schema.** `PlatformRepo` already supplies
the repo to every persisted platform resource; it supplies `schema`
beside it, read once through the kernel's Config module
(`package_surface` rule). A resource that sets its own `schema` keeps
it (fragment options are merged under the resource's own). Alternative:
a `search_path` on the application role. Rejected: the product's own
tables share the connection, so whichever schema comes first in the path
hides the other's `users`.

**D3. The platform's migrations run with Ecto's migration prefix.**
`mix lagrange.migrate` runs the platform's migration paths through
`Ecto.Migrator.run/4` with `prefix: schema`, which qualifies every
migration command that names no prefix and keeps the run's
`schema_migrations` in that schema. The product's own paths run without
it, as today. The platform pass first runs `CREATE SCHEMA IF NOT
EXISTS`. Raw `execute` SQL in a platform migration that names a table
unqualified is found by task 1.2 and given `prefix()`.

**D4. The split is refused at migrate.** Before the platform pass, when
a schema is named, the task reads `pg_tables` for the platform's table
names in `public`. Any found stops the run with their names, because
going on would leave the platform reading empty tables beside the
product's real ones: data the person would see as lost.

**D5. Setup and test helpers read the schema from the same Config
function.** `Database.own/*`, the grant loops, the kit's cleanup
`TRUNCATE` list and the isolation helpers' table reads take the
schema name instead of the literal `'public'`. The test kit does not
depend on the kernel for it: it reads the resource's
`AshPostgres.DataLayer.Info.schema/1`, which is the declared truth.

Enforcement: S1 to S4 of `platform/FR-245` in the kernel's suite; the
resource snapshots of S2 guard the unset default.

### Reuse record

- `Lagrange.Resource.PlatformRepo`: adopted, the one place every
  platform resource takes data-layer settings from.
- AshPostgres' `schema` option and `AshPostgres.DataLayer.Info.schema/1`:
  adopted (D1, D5).
- `Ecto.Migrator.run/4` `prefix:`: adopted (D3).
- `mix lagrange.migrate`, `mix lagrange.db.roles`,
  `Lagrange.Platform.Release.Database`: extended, not replaced.
- `LagrangeTestKit.Database` cleanup, `LagrangeTestKit.TenantIsolation`,
  `LagrangeTestKit.RowLevelSecurity`: extended (D5).

## Risks / Trade-offs

- [Raw SQL in a `fragment(...)` or `execute` names a platform table
  unqualified] → task 1.2 lists every one by `git grep` before any code
  moves, and S1 runs the whole sign-up path against a database whose
  `public` holds a same-named product table, so an unqualified read
  meets the wrong table and fails.
- [Row-level security policies created by migrations name their table]
  → they run inside the prefixed pass, so the table they name resolves
  in the schema; S4 proves it through the isolation helper.
- [A product sets the schema after its first deploy] → D4 refuses
  before the split happens.

## Migration Plan

Lagrange first; nothing changes for a product that sets nothing. A new
product sets the key before its first migrate. Rollback is a revert;
a database already migrated into a schema keeps its tables there.

## Open Questions

- Whether the hosting and engine packages' resources that run on a
  sandbox's logical database should follow the same setting. They do
  not collide with product tables today; left until a product asks.
