## ADDED Requirements

### Requirement: `deployment/FR-390` - a one-off release command starts the app offline and AshOban accepts it

`LagrangeApp.Release.start_offline/2` SHALL load the product's OTP application, and unless it is already started, set Oban to `testing: :manual` and the endpoint to `server: false`, merged over the product's own settings, before it starts the application and its dependencies. It SHALL NOT set Oban `plugins: false` or `queues: false`. The start SHALL succeed for a product whose AshOban triggers or scheduled actions need a cron, SHALL run no queue, plugin, cron or leader election, and SHALL leave inserted jobs in the database for a running node.

#### Scenario: a product with an AshOban cron starts offline {#deployment/FR-390/S1}
- **GIVEN** a fixture product with an AshOban scheduled action and the production Oban settings
- **WHEN** `start_offline/2` runs
- **THEN** it returns `{:ok, started}` and `Oban.config().testing` is `:manual`

#### Scenario: no job runs during a command {#deployment/FR-390/S2}
- **GIVEN** the started fixture of S1 and an inserted job on a queue the product configures
- **WHEN** the command ends
- **THEN** the job is still `available` in `oban_jobs`

#### Scenario: the endpoint does not take the port {#deployment/FR-390/S3}
- **GIVEN** `PHX_SERVER` set and the port taken by another process
- **WHEN** `start_offline/2` runs
- **THEN** it starts and the other process keeps the port

#### Scenario: plugins false is the known failure {#deployment/FR-390/S4}
- **GIVEN** the fixture of S1 with Oban `plugins: false`
- **WHEN** the application starts
- **THEN** AshOban raises that cron is not configured, so a kit that set `plugins: false` fails this scenario

### Requirement: `deployment/FR-391` - the pending-migrations count reads and never writes

`LagrangeApp.Release.pending_migrations/1` SHALL return the sorted versions of the migration files of the repo's migration paths that `schema_migrations` does not list, using one `select` on `schema_migrations`. It SHALL NOT call `Ecto.Migrator.migrations/1` or `/2`, SHALL NOT create or alter any table, and SHALL work for a database role without the right to create tables. When `schema_migrations` does not exist it SHALL return every version.

#### Scenario: an unprivileged role counts {#deployment/FR-391/S1}
- **GIVEN** a database role with `select` and no `create` right, and one unapplied migration file
- **WHEN** `pending_migrations/1` runs
- **THEN** it returns that version and the role has created nothing

#### Scenario: all applied is empty {#deployment/FR-391/S2}
- **GIVEN** every migration file applied
- **WHEN** `pending_migrations/1` runs
- **THEN** it returns `[]`

#### Scenario: no version table is every version {#deployment/FR-391/S3}
- **GIVEN** an empty database
- **WHEN** `pending_migrations/1` runs
- **THEN** it returns every migration version and creates no table

### Requirement: `deployment/FR-392` - the health contract answers 200 only on a database that is ready

`LagrangeApp.Health.check/1` SHALL return `{200, body}` only when the repo answers a query and `pending_migrations/1` is `[]`, with `body.status` `"ok"`. Otherwise it SHALL return `{503, body}` with `body.status` `"error"` and `body.reason` one of `"database_unreachable"`, `"migrations_pending"` or `"migrations_unknown"`, the last when the count itself fails; `migrations_pending` SHALL add `body.pending`, the number of versions. `LagrangeApp.Health.Plug` SHALL send that answer as JSON with a product version header the product names. The contract is the handler that `deployment/FR-387` requires of a served product, and the function SHALL be callable from the `serve.pending` expression without a web request.

#### Scenario: a ready database is 200 {#deployment/FR-392/S1}
- **GIVEN** a migrated database
- **WHEN** `check/1` runs
- **THEN** it returns `{200, %{status: "ok"}}`

#### Scenario: an empty database is 503 with a reason {#deployment/FR-392/S2}
- **GIVEN** the empty database of 2026-11-13, with no tables
- **WHEN** `check/1` runs
- **THEN** it returns `{503, %{status: "error", reason: "migrations_pending", pending: n}}` with `n` above 0

#### Scenario: an unreachable database is 503 {#deployment/FR-392/S3}
- **GIVEN** a repo whose connection is refused
- **WHEN** the plug answers a request
- **THEN** the status is 503 and the body reason is `database_unreachable`

#### Scenario: a failing count is 503, not a crash {#deployment/FR-392/S4}
- **GIVEN** a repo that answers a query but whose count raises
- **WHEN** `check/1` runs
- **THEN** it returns 503 with reason `migrations_unknown`
