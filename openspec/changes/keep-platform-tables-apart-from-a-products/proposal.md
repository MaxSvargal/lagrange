## Why

The kernel's resources write to tables with common names: `users`,
`tenants`, `tokens`, `memberships` and `invitations`, all in the
database's `public` schema. A product that already has tables with these
names cannot adopt the platform without renaming its own tables first.
RESHER hit this while moving onto the platform: its
`lib/resher/accounts/user.ex`, `invitation.ex`, `membership.ex`,
`token.ex` and `lib/resher/tenancy/tenant.ex` own exactly those five
names.

## What Changes

- A product may name one Postgres schema for the platform's tables
  (`config :lagrange_kernel, :table_schema, "lagrange"`). Every
  persisted platform resource then reads and writes its table in that
  schema, and the product's own tables stay where they are.
- The platform's migrations run in that schema, with their own
  migration history there, and the setup tasks that create roles, hand
  over ownership and clean test databases cover it.
- Unset, nothing changes: the tables stay in `public` and no migration,
  snapshot or table name moves.
- A database whose platform tables already exist in `public` and whose
  config now names a schema stops at migrate, naming the tables, instead
  of creating an empty second set beside the first.

## Non-Goals

- Renaming any platform table or adding a name prefix (design D1).
- Moving an existing product's platform tables from `public` into a
  schema. A product that wants that writes its own `ALTER TABLE ... SET
  SCHEMA` migration; this change only refuses the silent split.
- A schema per package. One setting covers every platform table.
- Generated accounts (`lagrange_gen` templates). Their tables are the
  product's own and the product names them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-245`, where the platform's tables live
  when a product names a schema.

## Impact

- `lagrange_resource`: `Lagrange.Resource.PlatformRepo` sets the
  resource's Postgres schema beside its repo.
- `lagrange_kernel`: its Config module reads `:table_schema`;
  `mix lagrange.migrate`, `Lagrange.Platform.Release.Database`
  (ownership and grants, which today read `schemaname = 'public'`) and
  `mix lagrange.db.roles` cover the schema.
- `lagrange_test_kit`: database cleanup and the tenant isolation and
  row-level security helpers find platform tables in the schema.
- Every package with persisted resources through the fragment
  (`lagrange_kernel`, `lagrange_billing`, `lagrange_storage` and the
  rest): raw SQL that names a platform table unqualified.

## Consumers

- RESHER: `lib/resher/accounts/user.ex` (`table "users"`), with
  `invitation.ex`, `membership.ex`, `token.ex` and
  `lib/resher/tenancy/tenant.ex`. It sets the schema and adopts the
  platform without renaming its tables.
- Axonn and Reelsberry: they set nothing and keep their tables in
  `public`.

Cost: one config key read by the kernel's Config module, one line in
the repo fragment, a prefix on the platform's migration run.
Escape hatch: leave the key unset; the tables stay in `public` as today.
