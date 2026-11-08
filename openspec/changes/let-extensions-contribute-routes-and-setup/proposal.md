## Why

`Lagrange.Extension` (`platform/FR-072`) lets a package bring children, queues, routes, boot checks and config rows, but three packages that need it do not implement it, and three things a product does at setup and boot have no extension point at all. So Axonn wires the framework by hand, and the next product copies the wiring:

- **Web faces.** lagrange_hosting's web face lives in Axonn: the cold-start plug, the TLS ask and release controllers, the AI gateway router, and the internal router that mounts them. The web kit's JSON API over the engine lives there too (`axonn_web/api/*`, 907 lines). So do the children the web and admin kits need (`IdentityAnnouncement`, `Auth.Throttle.Counter`, the guarded `InternalEndpoint`, `AtlasLive.Feed`). `Extension.routes/0` exists (`web-shell/FR-410`), but nothing contributes a loopback route or an endpoint plug, and hosting has no web dependency at all.
- **Setup.** lagrange_host's `product-setup.service.j2` runs `<Product>.Release.setup()`, and `product-rehearsal-export.j2` calls `<Product>.Release.rehearsal_export`. So every product writes a `Release` module that lists the framework's seed steps (`Lagrange.ModelAccess.Seed.run`, the billing plans and credit packs) and carries a 285-line rehearsal exporter that differs from the framework's needs only in `:axonn` and `Axonn.Repo`. The backups default `lagrange_product | capitalize` also names the wrong module for a multi-word product.
- **Boot and config.** The mailer's production checks are `raise`s in Axonn's `runtime.exs`. A hand-rolled `.env` loader sits in `config.exs`. The variables Axonn reads by hand have no owning row: the HTTP bind address, the sandbox DB password and maintenance database, and `SANDBOX_CREDENTIAL_KEY`. Renamed Oban workers survive as 171 lines of shims. The hosting port is a 127-line delegate whose only product word is its module name.

## What Changes

- **The web kit, admin kit and hosting implement `Lagrange.Extension`** (`web-shell/FR-431`). Each contributes its routes and children through `routes/0` and `children/1`. The web kit's JSON API and hosting's public routes mount through `lagrange_routes/1`.
- **Loopback routes** (`web-shell/FR-432`). A new optional `internal_routes/0` callback is expanded by `lagrange_internal_routes/1` in the router `LagrangeWeb.InternalEndpoint` serves. Hosting contributes `/internal/tls/authorize` and `/internal/release`; its `/gateway/v1` stays a public route through `routes/0`, where Axonn's router mounts it today.
- **Endpoint plugs** (`web-shell/FR-433`). A new optional `endpoint_plugs/0` callback is expanded by `lagrange_endpoint_plugs/0` in the product's endpoint, before its router. Hosting contributes its cold-start plug.
- **Setup steps and operator commands** (`platform/FR-224`, `platform/FR-225`).
  - **Setup.** Optional `setup_steps/0` callback. `Lagrange.Platform.Release.setup/0` runs the kernel's `steps/0`, then each registered extension's steps (a product's own extension last). It prints and halts as `run_steps/1` does today.
  - **Release module.** The host templates call it by default. `lagrange_release_module` and `lagrange_backup_rehearsal_module` default to `Lagrange.Platform.Release`.
  - **Operator commands.** Optional `operator_commands/0`. `mix lagrange.op NAME` runs a command in development, and `Lagrange.Platform.Release.op/2` runs it in a release.
- **The mailer checks its own configuration at boot** (`platform/FR-226`). The kernel's `boot_checks/0` stops a production boot with no mailer adapter, or with the UnisenderGo adapter and no key, naming the variable.
- **A development `.env` loader** (`platform/FR-227`). The kernel ships `priv/config/dotenv.exs`, and a product's `config.exs` imports it. It loads `.env`, falls back to the main checkout's `.env` from a git worktree, and never overrides a set variable.
- **Config rows** (`platform/FR-228`):
  - **Kernel:** `LAGRANGE_HTTP_BIND`, former name `<APP>_HTTP_BIND`.
  - **Hosting:** the sandbox database password (`LAGRANGE_SANDBOX_DB_PASSWORD`, former `<APP>_SANDBOX_DB_PASSWORD`), a `maintenance_database` default of `"postgres"`, and `SANDBOX_CREDENTIAL_KEY`.
  - **Guard:** a package test fails when a package's `lib` reads a `LAGRANGE_*` variable that no extension's `config_keys` declares.
- **The rehearsal export moves into the kernel** (`platform/FR-229`). `Lagrange.Platform.Release.rehearsal_export/2` holds the generic export. A new optional `rehearsal_rewrites/0` callback lets hosting contribute its credential re-encryption.
- **Renamed workers** (`platform/FR-230`). A new optional `renamed_workers/0` callback maps former worker names to current modules. Setup and boot rewrite the `worker` of each incomplete job that names a former one.
- **Hosting is the default hosting port** (`platform/FR-231`). When hosting is registered and the product configures no `Lagrange.Platform.Ports.Hosting`, the port resolves to hosting's own adapter.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: kit and hosting extensions contribute routes and children; loopback routes; endpoint plugs.
- `platform`: setup steps and operator commands; the mailer boot check; the dev `.env` loader; owned config rows and their guard; the rehearsal export; renamed workers; the default hosting port.

## Impact

- `lagrange_resource`: `Lagrange.Extension` gains the optional `internal_routes/0`, `endpoint_plugs/0`, `setup_steps/0`, `operator_commands/0`, `rehearsal_rewrites/0` and `renamed_workers/0`, with empty defaults.
- `lagrange_web_kit`:
  - `LagrangeWeb.Extension` (routes, children, JSON API);
  - `lagrange_internal_routes/1` and `lagrange_endpoint_plugs/0`;
  - the API modules move here.
- `lagrange_admin_kit`: `LagrangeAdminWeb.Extension` (the `AtlasLive.Feed` child).
- `lagrange_hosting`:
  - gains a `plug` dependency;
  - adds `Lagrange.Hosting.Web.*` (ColdStart, TlsAuthorize, Release, AiGateway as Plug modules);
  - its Extension gains `routes/0`, `internal_routes/0`, `endpoint_plugs/0`, `rehearsal_rewrites/0` and `config_keys` rows;
  - ships the default port adapter.
- `lagrange_kernel`:
  - `Lagrange.Platform.Release.setup/0`, `op/2`, `rehearsal_export/2`;
  - `mix lagrange.op`;
  - mailer `boot_checks`, the `LAGRANGE_HTTP_BIND` row and `priv/config/dotenv.exs`.
- `lagrange_host`: `product-setup*.service.j2` and the backups defaults name `Lagrange.Platform.Release`.
- Products, once they take the pin:
  - Axonn deletes `AxonnWeb.GatewayRouter`, `InternalRouter`, `Plugs.ColdStart`, the hosting controllers, `axonn_web/api/*`, the hand-started kit children, `Axonn.Release`'s setup and probe wrappers, `rehearsal_export.ex`, `renamed_workers.ex`, `release/ports/hosting.ex`, the mailer raises and the `.env` loader.
  - Axonn moves its own seeds into its extension's `setup_steps/0`.
  - Reelsberry drops its copies.

## Non-Goals

- Moving the organisation and billing UI into the web kit (audit C16). It is unverified and its own change.
- The `.env` loader's `AXONN_*` to `LAGRANGE_*` aliasing. `config_keys`' `former:` already reads the old names everywhere they apply.
- Pruning a product's `config.exs` package defaults. `mix lagrange_kernel.upgrade` already does it (audit C4).
- Deleting Axonn's duplicate `probe_sandbox`. `Lagrange.Hosting.SandboxProbe.run/0` exists, so that is a product-only cleanup (audit C9).

## Consumers

- `AxonnWeb.Endpoint`, `AxonnWeb.InternalRouter`, `AxonnWeb.GatewayRouter`, `AxonnWeb.Application`, `AxonnAdmin.Application`, `Axonn.Release`, `Axonn.Release.RehearsalExport`, `Axonn.Release.Ports.Hosting` and `apps/axonn/lib/axonn/hosting/renamed_workers.ex` each hand-wire what these points provide.
- Reelsberry has its own `Release` module and wires the same kit children.

Cost: six optional callbacks with empty defaults, two router macros, three small extension modules, and moved code: the hosting web face, the JSON API and the rehearsal export.
Escape hatch: a product can still mount, plug, start or seed anything itself. `lagrange_release_module` still names a product module when the inventory sets it, and every new callback is optional.
