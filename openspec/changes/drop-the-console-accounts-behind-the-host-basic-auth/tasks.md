## 1. Pages open without a session

- [x] 1.1 Write `monitoring-console/FR-032/S1` and `S2` first in `apps/lagrange_console/test/lagrange_console_web/access_test.exs`, replacing its three operator tests. S1 opens each of the nine pages from `build_conn()` with no session; S2 sends the four sign-in requests. Both are red on the base, where `/machines` redirects to `/sign-in`. Then:
  - remove `OperatorAuth`, `SessionController`, `SessionHTML`, `EnrollLive`, the `:operator` pipeline, the four routes and the `:require_operator` on_mount from `router.ex`, and rename the live session `:console` (design D1);
  - make `LagrangeConsole.Reads.sources/0`, `states/1` and `changes/2` read with `authorize?: false`, and drop `current_user` from the eight live pages (design D3);
  - remove `operator_conn/1`, `user_conn/1` and their helpers from `test/support/conn_case.ex`, and call sites in the ten page tests pass `conn` as it is;
  - delete `enroll_test.exs`, the `eqrcode` dependency, the `.sign-in` CSS rules, the `operator_password_auth?` line in `config/config.exs` and the `admin_base_url` line in `config/runtime.exs`.

  Verify: `cd apps/lagrange_console && MIX_DEPS_PATH="$PWD/../../deps" mix test` (every page test green with no session), and `git grep -n "Operators\|current_user\|operator_conn\|sign-in" apps/lagrange_console` finds nothing. Oracle: a router that keeps `/sign-in` fails S2; reads that still pass a `nil` actor raise `Forbidden` in S1. {tokens: 45000}
  Fault-injection: apps/lagrange_console/lib/lagrange_console_web/router.ex -- `get "/sign-in", SessionController, :new` kept in the browser scope
  Caught-by: apps/lagrange_console/test/lagrange_console_web/access_test.exs -- "no route answers a sign-in"
  Fault-injection: apps/lagrange_console/lib/lagrange_console/reads.ex -- `sources/0` reads `Observability.list_sources!(actor: nil)` without `authorize?: false`
  Caught-by: apps/lagrange_console/test/lagrange_console_web/access_test.exs -- "every page renders without a session"

## 2. The ingest keeps its machine key

- [x] 2.1 After 1.1, write `monitoring-console/FR-032/S3` in `apps/lagrange_console/test/lagrange_console_web/ingest_test.exs`: a post with no `authorization` header and one with `Bearer not-a-token` each answer 401 and add no `Batch`, and the enrolled source's post answers 200. No code changes. It guards that removing `:fetch_actor` leaves the `forward "/observe/v1"` line and `Lagrange.Observability.Ingest` as they are. Verify: `cd apps/lagrange_console && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_console_web/ingest_test.exs`. Oracle: an ingest that accepts a request with no header fails S3. {tokens: 10000}
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/ingest.ex -- `authenticate/1` returns the first unrevoked source when the `authorization` header is absent
  Caught-by: apps/lagrange_console/test/lagrange_console_web/ingest_test.exs -- "a post without its source token is refused"

## 3. The database keeps no operator

- [x] 3.1 After 1.1, write `monitoring-console/FR-032/S4` first in `apps/lagrange_console/test/lagrange_console/operator_rows_test.exs`. It makes an operator with `Lagrange.Operators.Commands.create/1`, plus a token, a passkey, a passkey challenge and an audit event, then runs the migration module's `up/0` through `Ecto.Migrator.run(Lagrange.Platform.TestRepo, [{version, module}], :up, all: true)` and counts the five tables. For the fresh database it creates an empty database, migrates it over `Lagrange.Platform.Migrations.paths/1` plus the console's directory, and drops it on exit, as `packages/lagrange_kernel/test/lagrange/platform_release_database_test.exs` does. It is red on the base, where no such migration exists.

  Then add `apps/lagrange_console/priv/repo/migrations/20261124120000_empty_the_operator_tables.exs` with the one `TRUNCATE` of design D2 and an empty `down/0`, and add the console's `priv/repo/migrations` to the list in `test/test_helper.exs`.

  Verify: the test, and `mix lagrange.migrations.check` accepts the migration. Oracle: a migration that names four of the five tables leaves an `operator_audit_events` row; a `TRUNCATE ... CASCADE` that reached another table fails the "every other table keeps its rows" count. {tokens: 30000}
  Fault-injection: apps/lagrange_console/priv/repo/migrations/20261124120000_empty_the_operator_tables.exs -- `operator_audit_events` left out of the `TRUNCATE`
  Caught-by: apps/lagrange_console/test/lagrange_console/operator_rows_test.exs -- "the migration leaves no operator"
  Fault-injection: apps/lagrange_console/priv/repo/migrations/20261124120000_empty_the_operator_tables.exs -- `DROP TABLE operator_passkey_challenges` in place of emptying it
  Caught-by: apps/lagrange_console/test/lagrange_console/operator_rows_test.exs -- "a fresh database migrates with the five tables present and empty"

## 4. Host and local run

- [x] 4.1 {no-behavior: deletes a role no inventory uses} Delete `packages/lagrange_host/priv/ansible/roles/console/`, `packages/lagrange_host/priv/ansible/molecule/console/` and the `{"console", ~w(console)}` row of `priv/ansible/roles/roles.exs` (design D5). Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test` and `git grep -n "role: console\|roles/console" packages/lagrange_host` finds nothing. {tokens: 10000}
- [x] 4.2 {no-behavior: dev configuration} Add the `:dev` block of design D6 to `apps/lagrange_console/config/config.exs`. Verify: with a local PostgreSQL, `cd apps/lagrange_console && mix ecto.create && mix run -e 'LagrangeConsole.Release.migrate()' && mix phx.server` serves `curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:4100/machines` as `200`, and `/sign-in` as `404`. {tokens: 10000}

## 5. Gates

- [x] 5.1 {no-behavior: gate runs} Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate drop-the-console-accounts-behind-the-host-basic-auth --strict`. Verify: each exits 0. {tokens: 10000}
