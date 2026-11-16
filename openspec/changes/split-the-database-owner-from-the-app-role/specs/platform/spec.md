## ADDED Requirements

### Requirement: `platform/FR-254` - a product may run its migrations as an owner role apart from the application role

When a product names an owner role for its repo, `mix lagrange.db.roles`
SHALL create the owner (login, `CREATEDB`, no superuser, no `BYPASSRLS`)
and the application role (no `CREATEDB`, no `CREATEROLE`, no superuser,
no `BYPASSRLS`) and make the owner own the database. `mix
lagrange.migrate`, `mix lagrange.db.own` and the release's migration
SHALL connect as the owner. After migrating, the application role SHALL
hold `SELECT, INSERT, UPDATE` and `DELETE` on every table and `USAGE`
and `SELECT` on every sequence of the platform's schema, existing and
created later, and SHALL own none of them; concurrent grant runs on one
database SHALL both succeed. `Release.verify/0` SHALL fail when the
application role owns a relation, is a superuser, holds `CREATEDB`,
`CREATEROLE` or `BYPASSRLS`, when `PUBLIC` holds `CONNECT`, or when a
relation lacks its grants. With no owner named, every one of these SHALL
behave as before.

#### Scenario: roles and database {#platform/FR-254/S1}
- **GIVEN** an owner `shop_owner` and an application role `shop_app` named for a repo, on a server with neither
- **WHEN** `mix lagrange.db.roles` runs twice
- **THEN** both roles exist with the attributes above, the database is owned by `shop_owner`, `PUBLIC` holds no `CONNECT`, and the second run changes nothing

#### Scenario: a table created by a later migration {#platform/FR-254/S2}
- **GIVEN** the roles of S1 and a migrated database
- **WHEN** a later migration creates a table and a sequence, and a test connected as `shop_app` writes a row and runs `ALTER TABLE` on it
- **THEN** the write succeeds without another grant run, and the `ALTER TABLE` is refused with `must be owner`

#### Scenario: verify reads the split back {#platform/FR-254/S3}
- **GIVEN** a database where `shop_app` owns one table, and a second where `shop_app` holds `BYPASSRLS`
- **WHEN** `Release.verify/0` runs as `shop_app` on each
- **THEN** each fails, naming the table or the attribute, and a correctly split database passes

#### Scenario: concurrent grants {#platform/FR-254/S4}
- **GIVEN** a split database
- **WHEN** two grant runs start at once, each after creating a table
- **THEN** both finish without `tuple concurrently updated`, and `shop_app` holds the grants on both tables

#### Scenario: no owner named {#platform/FR-254/S5}
- **GIVEN** a repo with no owner named
- **WHEN** `mix lagrange.db.roles`, `mix lagrange.migrate` and `mix lagrange.db.own` run
- **THEN** one role is created, runs the migrations and owns the tables, as before

#### Scenario: row-level security binds the application role {#platform/FR-254/S6}
- **GIVEN** a split database with rows of tenants `a` and `b` in a platform tenant table with row-level security applied
- **WHEN** a connection as `shop_app` sets tenant `a` and selects every row
- **THEN** it reads only tenant `a`'s rows, and `ALTER TABLE ... DISABLE ROW LEVEL SECURITY` as `shop_app` is refused
