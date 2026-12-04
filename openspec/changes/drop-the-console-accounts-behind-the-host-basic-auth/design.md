## Context

The console was built operator-only (`watch-the-platform-from-a-console-app`, design D5). The host put basic auth in front of it later, as every serve row gets (`deployment/FR-345`). The owner asked on 2026-11-24 to remove the console's accounts and authentication entirely, keep only basic auth on the server, and run the console locally without authentication.

## Decisions

### D1. What goes

The console keeps no notion of a person:

- `LagrangeConsoleWeb.OperatorAuth` (`lagrange@aacd5e92a:apps/lagrange_console/lib/lagrange_console_web/operator_auth.ex:1-63`) goes. So do `SessionController` and `SessionHTML` (sign-in and sign-out) and `EnrollLive` (an operator sets a password and TOTP secret from an invite link).
- In the router: the `plug OperatorAuth, :fetch_actor` line goes, along with the `:operator` pipeline, the routes `get`/`post "/sign-in"`, `delete "/sign-out"` and `live "/enroll"`, and `{OperatorAuth, :require_operator}` in the live session's `on_mount`. The live session keeps `{LagrangeConsoleWeb.Scope, :default}` and is renamed `:console`.
- `socket.assigns.current_user` goes from the eight live pages, and the actor argument goes from `LagrangeConsole.Reads.sources/1`, `states/2` and `changes/3`.
- In the tests: `operator_conn/1` and `user_conn/1` in `test/support/conn_case.ex` go, and every page test opens with the plain `conn`. `enroll_test.exs` goes. `access_test.exs` is rewritten for `FR-032`.
- In config:
  - `config :lagrange_kernel, :operator_password_auth?, true` (`apps/lagrange_console/config/config.exs:12`) goes;
  - `config :lagrange_kernel, :admin_base_url, System.fetch_env!("LAGRANGE_BASE_URL")` (`apps/lagrange_console/config/runtime.exs:18`) goes, since it only built invite links;
  - the `eqrcode` dependency (`apps/lagrange_console/mix.exs:36`) goes, since only `EnrollLive` draws a QR code;
  - the `.sign-in` rules (`apps/lagrange_console/priv/static/assets/console.css:237-239`) go.
- The requirement `monitoring-console/FR-007` goes, as a REMOVED delta. `FR-032` keeps its second half, that the console adds no machine.

### D2. The operator rows go; the operator tables stay

The owner said remove entirely and keep no data. The rows go: a console migration, `apps/lagrange_console/priv/repo/migrations/20261124120000_empty_the_operator_tables.exs`, runs `TRUNCATE operator_audit_events, operator_passkey_challenges, operator_passkeys, operator_tokens, operators`. The foreign keys among the five tables all point inside the set, so no `CASCADE` is needed and no other table loses a row. `down/0` does nothing, because the data is not kept.

`Lagrange.Platform.Migrations.paths/1` adds the repo's own `otp_app` directory after the kernel's layers (`packages/lagrange_kernel/lib/lagrange/platform_migrations.ex:30-46`). So the migration runs in the console's database only, through `LagrangeConsole.Release.migrate()` on `lagrange-serve` install. Its version sorts after every kernel migration on main (latest `20261119225744`).

A migration that drops the tables was considered and rejected:

- The kernel owns the five tables for every product's admin. `lagrange_admin_kit` reads them in 30 files.
- Kernel migrations still change them after they were created: `packages/lagrange_kernel/priv/repo/migrations/20261023125354_add_platform_hot_path_indexes.exs:14`, `packages/lagrange_kernel/priv/repo/migrations/20261028214908_add_platform_tenant_policies.exs:16` and `packages/lagrange_kernel/priv/repo/migrations/20261114053123_restrictive_tenant_policy_kernel.exs:124`. The next such migration would fail `migrate` on the console's database, and `lagrange-serve` would roll the install back.
- The kernel's crontab runs `PasskeyChallengeExpiryWorker` over `operator_passkey_challenges` every 15 minutes in every product that boots the platform (`packages/lagrange_kernel/lib/lagrange/platform_kernel.ex:35`, `packages/lagrange_kernel/lib/lagrange/operators/operators.ex:394`). Without the table it would fail every 15 minutes in the console.

Dropping the schema for one product would need a kernel switch to leave the operators layer out. That is a kernel change nobody asked for, so it is not made. Empty tables carry no account. With no route that reads them, no person can sign in with one.

`users` rows are left. The console never had a route that makes a user, and the kernel owns that table for product accounts.

### D3. Pages read without an actor

Observability's `Source`, `State` and `StateEvent` forbid every read (`packages/lagrange_observability/lib/lagrange/observability/source.ex:23-27`). Only the operator bypass that `Lagrange.Resource` prepends lets a read through (`packages/lagrange_resource/lib/lagrange/resource/operator_access/transformers/prepend_bypass.ex:31`). With no operator, `Reads.sources/1`, `states/2` and `changes/3` (`apps/lagrange_console/lib/lagrange_console/reads.ex:17-40`) would raise `Forbidden`.

They read with `authorize?: false` instead. This is how the domain's own event, count and record-source reads already work (`packages/lagrange_observability/lib/lagrange/observability/observability.ex:102`, `:198`, `:226`). The resources and their policies do not change. Tenants and product users never reach these resources, because the console's endpoint is their only route and basic auth guards it.

### D4. Basic auth stays in front of every page; the ingest is behind it too

The serve role writes the console's Caddy site from `packages/lagrange_host/priv/ansible/roles/loop_host/templates/serve-site.caddy.j2:2-19` (task "The row's Caddy site, behind basic auth", `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/serve_row.yml:200-208`). The site has exactly three handlers:

1. `path /_lagrange/enter/<enter_link>` sets the entry cookie and redirects to `/` (`:4-8`).
2. A request that carries `__Host-lagrange_enter=<enter_cookie>` is proxied (`:9-12`).
3. Every other request goes through `basic_auth { <name> <hash> }`, then the proxy (`:13-18`).

The link and the cookie are derived from the basic auth password and change with it (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/serve_row.yml:101-112`). No path is exempt. The release listens on `127.0.0.1` only (`apps/lagrange_console/config/runtime.exs:13`), so the Caddy site is the only way in from another machine. Every console page, `/live` and `/project` therefore sits behind basic auth or its derived cookie.

`/observe/v1` is behind the same basic auth. It is not exempt, and this change does not exempt it. The ingest's own check stays: a `Bearer` source token, refused with 401 when it is missing, unknown or revoked (`packages/lagrange_observability/lib/lagrange/observability/ingest.ex:47-54`). The observe agent sends that bearer header and nothing else (`packages/lagrange_observability/lib/lagrange/observability/agent.ex:396`). So:

- an agent on the host posts to `http://127.0.0.1:<port>/observe/v1` with its token alone;
- an agent elsewhere that is pointed at the console's public name is refused by Caddy's basic auth before the ingest sees it.

The dev server's `lagrange_observe_url` lives in its inventory, outside this repository. The role's default is empty (`packages/lagrange_host/priv/ansible/roles/alerting/defaults/main.yml:39`). Which URL the dev server's agents post to is NOT MEASURED here, and the change does not depend on it.

### D5. The `console` role goes

`packages/lagrange_host/priv/ansible/roles/console/` serves the console at `console.<host>` with a Caddy site that has no basic auth (`lagrange@aacd5e92a:packages/lagrange_host/priv/ansible/roles/console/templates/console.caddy.j2:1-3`). Its read-back asserts that `/machines` answers 302 or 403 without a session (`lagrange@aacd5e92a:packages/lagrange_host/priv/ansible/roles/console/tasks/main.yml:70-79`). After D1 that page answers 200. The role would then fail its own read-back, or, with the assertion relaxed, publish the console with no authentication at all.

The server serves the console as the `lagrange` row's `serve:` staging (`./.gatehouse.exs:188`, `packages/lagrange_host/usage-rules/hosts.md:55`). Only the role's own Molecule scenario names `role: console`. So the role, its Molecule scenario and its row in `packages/lagrange_host/priv/ansible/roles/roles.exs:18` are deleted.

Giving the role its own basic auth would copy the serve role's secret, hash and entry link into a second template that nothing uses. It was rejected.

### D6. Local run

`mix phx.server` in dev serves nothing today (Evidence). A `:dev` block in `apps/lagrange_console/config/config.exs` gives:

- the endpoint `http: [ip: {127, 0, 0, 1}, port: 4100]`, a dev-only `secret_key_base` and `check_origin: false`;
- `LagrangeConsole.Repo` a `url` from `DATABASE_URL`, defaulting to `ecto://postgres:postgres@localhost/lagrange_console_dev`.

With D1 there is no sign-in, so every page opens at `http://127.0.0.1:4100/`. Browsers treat `127.0.0.1` as a secure context, so the session cookie's `secure: true` still works for the project switch. Tests open every page from `Phoenix.ConnTest.build_conn()` with no session.

### D7. Env keys

The kernel requires `LAGRANGE_BASE_URL`, `LAGRANGE_IDENTITY_FROM` and `LAGRANGE_TOKEN_SIGNING_SECRET` in prod for every product (`packages/lagrange_kernel/lib/lagrange/platform_kernel.ex:127-153`). `Lagrange.Product.Runtime.config/2` raises without them, and the console boots the kernel's platform. So they stay in the console's environment even though no console account uses them.

The console's own `admin_base_url` line (D1) goes, but the variable stays required by the kernel row. The Swoosh Logger adapter line stays: the console sends no mail, and a kernel mail path reached by mistake logs instead of raising. `LAGRANGE_ADMIN_PASSWORD_AUTH` was never set for the console; the `config.exs` line set the option directly, and it goes.

## Evidence

MEASURED 2026-11-24 on `origin/main` at `526adf831`:

- **Routes that go** (`lagrange@aacd5e92a:apps/lagrange_console/lib/lagrange_console_web/router.ex:26-32`): `GET /sign-in`, `POST /sign-in`, `DELETE /sign-out`, `live /enroll`.
- **Routes that stay:** `forward /observe/v1` (`:21`), `POST /project` (`:38`), and the nine live routes (`:42-50`).
- **Files that go, 314 lines plus about 40 lines of the conn case:**
  - `operator_auth.ex` (63 lines);
  - `controllers/session_controller.ex` (31);
  - `controllers/session_html.ex` (33);
  - `live/enroll_live.ex` (127);
  - `test/lagrange_console_web/enroll_test.exs` (60);
  - `operator_conn/1` and `user_conn/1` with their helpers, about 40 of the 64 lines of `test/support/conn_case.ex`.
- **Call sites:** `operator_conn` is called in 10 test files (26 calls). `socket.assigns.current_user` is read 10 times in 8 live pages.
- **Tables emptied, not dropped:** `operators`, `operator_tokens`, `operator_passkeys`, `operator_passkey_challenges`, `operator_audit_events` (kernel snapshots under `packages/lagrange_kernel/priv/resource_snapshots/repo/`). Their only foreign keys point inside the set (`packages/lagrange_kernel/priv/repo/migrations/20260929154214_add_operators.exs:69-77`, `packages/lagrange_kernel/priv/repo/migrations/20261012111250_add_passkeys.exs:56-63`).
- **Dev config:** `Config.Reader.read!("config/config.exs", env: :dev)` gives the endpoint `render_errors`, `adapter` and `live_view` only: no `:http`, no `:secret_key_base`, no `:server`. The repo has no URL. `:lagrange_kernel` keys: `Lagrange.Tenancy.Tenant`, `operator_password_auth?`, `product`, `repo`.
- **The header** (`apps/lagrange_console/lib/lagrange_console_web/components/layouts.ex:23-61`) holds the brand, the page links, the project switch and the live mark. No operator name and no sign-out link, so nothing there changes.
- **The `console` role** is named by no inventory in this repository and by no generated playbook. `git grep "role: console"` finds only `lagrange@aacd5e92a:packages/lagrange_host/priv/ansible/molecule/console/converge.yml:21`.
- **The live Caddy files** under `/etc/caddy` are not readable by dev2. The proof in D4 is from the template, not from the live host.

## Risks

- A browser tab left open on the old sign-in page gets a 404 after the deploy. It reloads `/` behind basic auth.
- Anyone who has the basic auth password or the entry link now sees every page without a second factor. This is what the owner asked for. The entry link should be treated as the password.
