## Why

The owner, on 2026-11-24: "You may remove the accounts and the authentication from the Lagrange console entirely; on the server only basic auth stays. Run it locally without authentication."

Today the console asks for two sign-ins on the server, and it cannot be opened locally without making an operator first:

- Every request runs `plug OperatorAuth, :fetch_actor` (`lagrange@aacd5e92a:apps/lagrange_console/lib/lagrange_console_web/router.ex:14`). Every page sits behind the `:operator` pipeline and `on_mount: [{OperatorAuth, :require_operator}, ...]` (`lagrange@aacd5e92a:apps/lagrange_console/lib/lagrange_console_web/router.ex:17-19`, `lagrange@aacd5e92a:apps/lagrange_console/lib/lagrange_console_web/router.ex:40-41`). A visitor with no session is sent to `/sign-in` (`lagrange@aacd5e92a:apps/lagrange_console/lib/lagrange_console_web/operator_auth.ex:40-41`).
- `/sign-in`, `/sign-out` and `/enroll` (`lagrange@aacd5e92a:apps/lagrange_console/lib/lagrange_console_web/router.ex:26-32`) take an operator's email, password and TOTP code (`lagrange@aacd5e92a:apps/lagrange_console/lib/lagrange_console_web/controllers/session_controller.ex:9-25`). The enrollment page sets that password and secret from an emailed or printed link (`lagrange@aacd5e92a:apps/lagrange_console/lib/lagrange_console_web/live/enroll_live.ex:1-8`). `/enroll` is operator enrollment, not machine enrollment: machines are enrolled by converge (`observability/FR-024`).
- The server already puts basic auth in front of the whole site. The serve row's Caddy site sends every request through `basic_auth` unless it carries the entry cookie, which is derived from the same password (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/serve-site.caddy.j2:4-18`, `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/serve_row.yml:101-112`). So the person types a basic auth password and then an operator password and a TOTP code.
- Every test page signs in through a full operator enrollment first (`lagrange@aacd5e92a:apps/lagrange_console/test/support/conn_case.ex:26-51`). Ten test files call `operator_conn`, 26 times.
- `mix phx.server` in dev serves nothing: `config/config.exs` evaluated for `:dev` gives the endpoint no `:http`, no `secret_key_base` and the repo no URL (MEASURED 2026-11-24, design Evidence).

## What Changes

- **Operator accounts leave the console** (REMOVED `monitoring-console/FR-007`, ADDED `monitoring-console/FR-032`):
  - `OperatorAuth`, the session controller and its HTML, `EnrollLive`, and the `/sign-in`, `/sign-out` and `/enroll` routes go.
  - The `:operator` pipeline, the `:require_operator` on_mount and the `current_user` assign go.
  - The test helpers `operator_conn/1` and `user_conn/1`, `enroll_test.exs`, the `eqrcode` dependency, the `.sign-in` CSS rules, the `operator_password_auth?` setting and the `admin_base_url` line go. They served operator sign-in and invite links only.
- **Pages read without an actor.** `LagrangeConsole.Reads` stops taking an actor and reads sources and states with `authorize?: false`, as its event and gate-step reads already do (design D3). The host's basic auth is the gate.
- **The console's database keeps no operator.** A migration owned by the console empties the five operator tables in the console's own database. The data is not kept. The tables stay because the kernel owns them for every product's admin (design D2).
- **What stays:**
  - The machine ingest at `/observe/v1` and its source bearer token.
  - The project switch (`post "/project"`, `Scope`), which now runs without an actor.
  - The basic auth of the serve row, untouched.
- **The `console` host role goes** (design D5). Its Caddy site has no basic auth, and its read-back expects a refusal without a session. The server serves the console through the `lagrange` row's `serve:` staging only.
- **The console runs locally.** A `:dev` block gives the endpoint a local listener and a dev-only key and gives the repo a local database, so `mix phx.server` serves every page with no sign-in (design D6).
- No page shows a signed-in operator today: the header holds the brand, the pages and the project switch only. Nothing there changes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `monitoring-console`: `FR-007` (only an operator signs in) is removed. `FR-032` takes its place: no page asks anyone to sign in, no route answers a sign-in, the ingest keeps its machine token, the console's database holds no operator, and the console still adds no machine.

## Impact

- **Order:** depends on `watch-the-platform-from-a-console-app`, which adds `monitoring-console/FR-007` and is approved with two tasks open. This change removes that requirement, so it archives after it.
- `apps/lagrange_console`:
  - `lib/lagrange_console_web/router.ex`, `lib/lagrange_console/reads.ex` and the eight live pages that read `current_user`;
  - removed: `operator_auth.ex`, `controllers/session_controller.ex`, `controllers/session_html.ex`, `live/enroll_live.ex`;
  - `config/config.exs` and `config/runtime.exs`, `mix.exs` (`eqrcode`), `priv/static/assets/console.css`;
  - new: `priv/repo/migrations/20261124120000_empty_the_operator_tables.exs`;
  - tests: `test/support/conn_case.ex`, `access_test.exs`, `ingest_test.exs`, a new `test/lagrange_console/operator_rows_test.exs`, every page test that called `operator_conn`, `test/test_helper.exs` (the console's migration directory), and removed `enroll_test.exs`.
- `packages/lagrange_host`: removed `priv/ansible/roles/console/` and `priv/ansible/molecule/console/`, and the `console` row of `priv/ansible/roles/roles.exs`.
- **Unchanged:**
  - `lagrange_kernel`: operators, their tables, their crontab and their env rows;
  - `lagrange_admin_kit`, `lagrange_observability`;
  - the `loop_host` serve role and its Caddy template.
- **Collision:** the sibling drafts `draft/consru-1124` (English and Russian versions) and `draft/consgap-1124` (unconnected figures) edit the same live pages. The live pages' edit here is mechanical (`current_user` out of the `Reads` calls), so whichever lands second rebases.

## Non-Goals

- **Dropping the operator tables or the kernel's identity env keys.** `LAGRANGE_IDENTITY_FROM`, `LAGRANGE_TOKEN_SIGNING_SECRET` and `LAGRANGE_BASE_URL` are kernel rows required in prod for every product that boots the platform. Making them optional for a product with no accounts is a kernel change nobody asked for (design D2, D7).
- **Changing the serve role's basic auth, its entry link, or where machines send records.** This change only proves that basic auth stays in front (design D4).
- **The operator admin of other products.** `lagrange_admin_kit` keeps its sign-in.

## Consumers

- The Lagrange monitoring console (`apps/lagrange_console`), served as `lagrange-console` on the dev server and run locally by the owner.
