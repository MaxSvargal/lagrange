## Context

See proposal.md, Why. Verified facts:

- **Extensions today.** `Lagrange.Extension` (`packages/lagrange_resource/lib/lagrange/extension.ex`) has `children/1`, `queues/0`, `crontab/0`, `routes/0`, `ash_domains/0`, `migrations_path/0`, `provides/0`, `requires/0`, `boot_checks/0`, `config_keys/0`, `boot/0`, `running/0` and `suite/0`. Optional callbacks fall back to `@empty`.
  - Implementers: billing, engine, hosting, model access, observability, storage and the kernel.
  - The web kit and admin kit have none.
  - A product may implement the behaviour too; Axonn's `Axonn.Environment` does.
- **Routes.** `LagrangeWeb.Router.lagrange_routes/1` expands every registered extension's `routes/0` (`web-shell/FR-410`). `LagrangeWeb.InternalEndpoint` dispatches to `config(:router)`, a product module.
- **Hosting's web face.** lagrange_hosting depends on `phoenix_pubsub` but not `plug` or `phoenix`. The web kit depends on engine, kernel, billing and storage, not hosting; both sit in the `framework` layer of `ops/layers.exs`. Axonn holds the pieces:
  - `AxonnWeb.Plugs.ColdStart`, plugged in `AxonnWeb.Endpoint`;
  - `TlsAuthorizationController`, which calls `Lagrange.Hosting.Routing.authorize_hostname`;
  - `ReleaseController`;
  - `GatewayRouter`, which sends `/chat` and `/embeddings` to `AiGatewayController`, and which `forward "/gateway/v1"` mounts on the public router.
- **Setup.** `product-setup.service.j2` and `product-setup@.service.j2` run `{{ lagrange_release_module }}.setup()`. The default is the product's name camelised plus `.Release`. `product-rehearsal-export.j2` calls `{{ lagrange_backup_rehearsal_module }}.rehearsal_export`, defaulting to `lagrange_product | capitalize ~ ".Release"`, which is wrong for `my_shop`.
  - `Lagrange.Platform.Release` already has `steps/0` (roles, migrate, own, verify), `run_steps/1` and `operator_command/1`.
  - Axonn's `Release.setup` adds `harden`, `seed_skills`, `seed_plan_caps` (`Lagrange.ModelAccess.Seed.run`), `seed_billing_plans`, `seed_credit_packs` and `seed_templates`.
- **Rehearsal export.** Axonn's `rehearsal_export.ex` is generic apart from `:axonn`, `Axonn.Repo`, `/etc/axonn/secrets`, `/etc/axonn/axonn.env` and its `AXONN_REHEARSAL_RECIPIENT`, and it scans the export for production secrets before it leaves the host. It uses `Lagrange.Hosting.ReencryptCredentials`. The kernel cannot depend on hosting.
- **Config rows.**
  - The kernel already owns `PHX_HOST`, `PORT`, `SECRET_KEY_BASE`, `DATABASE_URL` and `POOL_SIZE`. `listen/1` binds all interfaces, and no row lets an operator bind loopback.
  - Hosting's `:sandbox_database` keys have hostname, socket dir, port and username, but no password and no maintenance database.
  - `SANDBOX_CREDENTIAL_KEY` (`config :ash_sandbox, AshSandbox.EncryptedSecret`) has no row; hosting owns the encryption.
- **Mailer.** The kernel defines `Lagrange.Mailer.UnisenderGo.Credential.config_keys/0` and no boot check.

## Goals / Non-Goals

**Goals:** a product with the framework's packages registered writes no router line, plug, child, setup step, export or port adapter for framework behaviour.

**Non-Goals:** a plugin system for LiveViews, or moving product UI into the kits.

## Decisions

### D1. Hosting's web face is Plug modules inside lagrange_hosting

`Lagrange.Hosting.Web.ColdStart`, `TlsAuthorize`, `Release` and `AiGateway` become `Plug` modules, and hosting gains `{:plug, "~> 1.16"}`. Phoenix routes accept any plug as a target, and `forward` takes any plug, so hosting's quoted `routes/0` and `internal_routes/0` need no Phoenix.

Alternatives rejected:
- *The web kit holds hosting's controllers behind `Code.ensure_loaded?`.* The web kit would compile code for a package it does not depend on, and a product without hosting would carry dead modules.
- *Hosting depends on Phoenix.* That pulls a web framework into a runtime package whose web surface is four endpoints.
- *A new `lagrange_hosting_web` package.* That is one more package to version for four plugs.

### D2. Loopback routes and endpoint plugs are two optional callbacks

- `internal_routes/0` returns quoted routes, like `routes/0`. `lagrange_internal_routes/1` expands them in the router the internal endpoint serves.
- `endpoint_plugs/0` returns `[{plug, opts}]`. `lagrange_endpoint_plugs/0` expands them, in registration order, at the point the product calls it (before `plug Router`).
- A public route in `internal_routes/0` is impossible by construction: the macro only expands it in the internal router.

Alternative rejected: a `scope:` option on `routes/0`. It would mix the two trust levels in one callback that `lagrange_routes/1` must then filter, and a missed filter publishes a loopback path.

### D3. The kits' extensions

- `LagrangeWeb.Extension`:
  - `children/1`: `IdentityAnnouncement`, `Auth.Throttle.Counter`, and `InternalEndpoint` when its port is configured;
  - `routes/0`: the JSON API under `/api/v1`, moved from Axonn's `axonn_web/api/*`, which reads only the engine.
- `LagrangeAdminWeb.Extension`:
  - `children/1`: `AtlasLive.Feed`;
  - routes stay with `use LagrangeAdminWeb.Routes` (`admin-console/FR-059`).

Both register `default:`.

### D4. Setup runs the kernel's steps, then the extensions'

`setup_steps/0` returns `[{name, fun}]` in the shape of `steps/0`. `Lagrange.Platform.Release.setup/0` runs:
1. the kernel's steps;
2. `harden`, moved into the kernel from Axonn's `Release`;
3. each registered extension's steps in registration order, with the product's own extension last.

It uses `run_steps/1`. Model access declares `seed_plan_caps`, and billing declares `seed_billing_plans` and `seed_credit_packs`. A step name two extensions declare stops setup before any step runs.

`lagrange_release_module` and `lagrange_backup_rehearsal_module` default to `Lagrange.Platform.Release`. That also fixes the multi-word default.

### D5. Operator commands are declared data, run by one task

`operator_commands/0` returns `[{name, {module, function}, summary}]`.
- `mix lagrange.op NAME ARGS…` runs one in development.
- `Lagrange.Platform.Release.op(name, args)` runs one in a release through `operator_command/1`, with its printing and halting.
- The kernel declares the existing `operators.create`, `enable` and `disable`.
- Accounts declares `telegram.register`.
- Operators declares `grant_agent_configuration` and `revoke_agent_configuration`.
- Hosting declares `db.provisioner`.

The existing `mix lagrange.operators.*` tasks stay as names for the same functions.

### D6. Boot checks for the mailer

The kernel's `boot_checks/0` adds `:mailer`. In `:prod`, it fails with no `Lagrange.Mailer` adapter, or with the UnisenderGo adapter and no key, naming `UNISENDER_GO_API_KEY`. Under the product rule, a non-production boot logs the same text and continues.

### D7. The dev `.env` loader is a config file the product imports

A product's `config.exs` cannot call dependency code, but it can `import_config` a file by path. The kernel ships `priv/config/dotenv.exs`, which loads `.env` from the project root. In a git worktree it falls back to the main checkout's `.env`, through `.git`'s `gitdir`. It never overrides a set variable and does nothing in `:prod`. `mix lagrange_kernel.install` writes the `import_config` line.

Alternative rejected: a runtime loader in `Application.start`. Config read at compile time would already be wrong.

### D8. Config rows and their guard

- **Kernel:** `LAGRANGE_HTTP_BIND` parses an IP into the endpoint's `http: [ip: …]`. It defaults to all interfaces, as today. Its `former:` is `<APP>_HTTP_BIND`.
- **Hosting:**
  - a `password` row under `:sandbox_database` (`LAGRANGE_SANDBOX_DB_PASSWORD`, former `<APP>_SANDBOX_DB_PASSWORD`);
  - a `maintenance_database` key defaulting to `"postgres"`;
  - a `SANDBOX_CREDENTIAL_KEY` row for `config :ash_sandbox, AshSandbox.EncryptedSecret`, required in prod.
- **Guard:** `config_keys_cover_reads_test.exs` lists `System.get_env("LAGRANGE_…")` and `System.fetch_env` reads under each package's `lib/`, and fails on a name no extension declares.

### D9. The rehearsal export and its rewrites

`Lagrange.Platform.Release.rehearsal_export(dir, opts)` holds Axonn's export with the app, repo and Ash domains taken from configuration, the secrets and env file read from `/etc/<product>`, the recipient from `LAGRANGE_REHEARSAL_RECIPIENT` (the name `product-rehearsal-export.j2` exports), and Axonn's scan for production secrets kept (SCR-002). `rehearsal_rewrites/0` returns `[{name, fun(repo, opts)}]`, run in order after the copy. Hosting declares `reencrypt_credentials` (`Lagrange.Hosting.ReencryptCredentials`).

### D10. Renamed workers

`renamed_workers/0` returns `%{"Former.Name" => CurrentModule}`. An extension may only map former names to its own modules. A setup step `rename_workers`, run again from the kernel's `boot/0`, updates `oban_jobs.worker` for jobs in `available`, `scheduled` and `retryable`. The boot pass catches jobs a still-serving old slot inserts during a cutover. The step is idempotent and logs the count.

Alternative rejected: keep shim modules. Each is a module per renamed worker, kept forever because nobody knows when the queue is drained.

### D11. Hosting is the default hosting port

`Lagrange.Platform.Ports.Hosting`'s resolver returns `Lagrange.Hosting.PlatformPort` when the application env names none and hosting is registered. Axonn's adapter moves there unchanged, apart from its name.

### Reuse record

- `routes/0` and `lagrange_routes/1` (`web-shell/FR-410`): the model for D2's macros.
- `steps/0`, `run_steps/1` and `operator_command/1`: reused by D4 and D5.
- `config_keys`' `former:` with `<APP>`: replaces the `.env` loader's aliasing and Axonn's `environment.ex` rows.
- `Lagrange.Hosting.ReencryptCredentials` and `SandboxProbe.run/0`: reused unchanged.

### Enforcement

Each scenario in `contract.yaml` has its test. `FR-228`'s guard is a package test in the kernel that reads every package's `lib`.

## Risks / Trade-offs

- [An extension's route collides with a product route] → Phoenix raises on duplicate routes at compile time, naming both.
- [Setup order changes for Axonn] → D4 keeps Axonn's order: kernel steps, harden, framework seeds, then product seeds. The test asserts it.
- [`rename_workers` at boot touches `oban_jobs` on every boot] → It is one indexed update with a `worker = ANY($1)` filter, and a no-op when the map is empty.

## Migration Plan

1. Land the callbacks and the kits' extensions; products keep working, because every callback is optional.
2. Axonn takes the pin, deletes the files the proposal lists one area at a time, and runs its suites after each.
3. Rollback: re-pin.
