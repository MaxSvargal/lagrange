# lagrange_app usage rules

What an application written by `lagrange_gen` runs on: its Repo's
PostgreSQL extensions, its configuration, clock and port seams, and the
probe and wiring checks the platform runs inside it.

- The application depends on it in every environment, by its copy under
  `vendor/lagrange_app` until the SDK is published.
- Read configuration through `LagrangeApp.Config.get_env/3`, OS variables
  through `LagrangeApp.Env.get/2`, the time through `LagrangeApp.Clock.now/0`
  and a port's implementation through `LagrangeApp.Port.impl/2`. Never call
  `Application.get_env`, `System.get_env` or `DateTime.utc_now` directly in
  application code: the test kit fakes these seams.
- The Repo installs its extensions through
  `LagrangeApp.Extensions.Migration`; do not hand-write `CREATE EXTENSION`.
- `LagrangeApp.Traits` and its modules (author, member, attach, stage
  history) are what the generated traits share at run time. Use them rather
  than restating that logic in a resource.
- `LagrangeApp.Probe.command/0` and `LagrangeApp.Wiring.command/0` are run by
  the platform. An application does not call them from its own code.
- `LazyHTML` and `Phoenix.ConnTest` are optional: list them for tests only.
- A release command (seed, check, any one-off task) starts the product with
  `LagrangeApp.Release.start_offline/2`: Oban in `testing: :manual` and every
  endpoint with `server: false`, so an AshOban cron still configures and no
  queue, plugin or port is taken. Never set Oban `plugins: false` or
  `queues: false` for this.
- Count the migrations a database lacks with
  `LagrangeApp.Release.pending_migrations/1`: one `select` on
  `schema_migrations`, no write, so a read-only role can run it. Never call
  `Ecto.Migrator.migrations/1` for a count: it creates the version table.
  A product with several migration paths names them in
  `config :lagrange_app, LagrangeApp.Release, migration_paths: [...]`.
- A served product answers its health route with
  `LagrangeApp.Health.check/1` through `LagrangeApp.Health.Plug`
  (`forward "/healthz", LagrangeApp.Health.Plug, repo: MyApp.Repo, version: ...`):
  200 only when the repo answers and no migration is pending, else 503 with
  `database_unreachable`, `migrations_pending` or `migrations_unknown`. Call
  `check/1` itself where there is no request. Extra checks (storage, queues)
  go on the product's own readiness route.
- A product that adopts the kit deletes its own copy and keeps a thin
  `Release` for its own commands (tenant creation, migrating as the owner
  role). In RESHER that is about 161 lines, counted 2026-11-14: 77 of
  `lib/resher/release.ex`, 60 of `lib/resher/platform/health.ex` and 24 of
  `lib/resher_web/controllers/health_controller.ex`. Adoption is the
  product's change and is not forced.
