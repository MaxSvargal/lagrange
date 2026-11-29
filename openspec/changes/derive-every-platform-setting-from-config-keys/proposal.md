## Why

A product author who adds the platform to a product still writes most of its configuration by hand. Axonn's `config/runtime.exs` is 690 lines. Its line 6 (`axonn@3c750c545:config/runtime.exs:6`) already applies `Lagrange.Product.Runtime.config/2`, which writes every setting an extension's `config_keys` row declares. The rest of the file then reads at least 45 of those same variables again by hand. The result:

- **Two readers per setting.** Each secret and switch is read twice, only one reader is tested, and the two can disagree. For example, Axonn joins `PHX_HOST` into the platform origins, while hosting's row does not.
- **Settings with no row.** Some settings the packages need have no row at all:
  - the Telegram bot token;
  - the Unisender Go key and endpoint;
  - the payment providers' secrets;
  - the OTLP endpoint that turns tracing on;
  - the gateway socket's `XDG_RUNTIME_DIR` fallback;
  - the production sandbox slice and its limits.

  Every product has to know and copy them.
- **No-op rows.** `Axonn.Environment` is 69 lines of rows that write nothing. They exist only so the host playbook lists variables that `runtime.exs` reads by hand.
- **A third copy of a framework rule.** Reelsberry re-implements the blank-as-unset rule in its own `runtime.exs`.

## What Changes

- **Every variable a runtime package reads has a row in that package** (`platform/FR-324`). `platform/FR-228`'s guard covers `LAGRANGE_*` names only. It widens to every name a runtime package reads, except the process and tool names it lists. The missing rows are added in the package that reads each setting:
  - the kernel's Telegram token and Unisender Go key;
  - payments' Stripe, YooKassa and Ameriabank secrets, through a rows-only payments extension;
  - the engine's OTLP-driven tracing default and exporter;
  - hosting's gateway socket fallback and its production sandbox limits.
- **A row can hold a per-environment default and can be listed without being written** (`platform/FR-325`). A `default_in: [prod: value]` row is written in that environment when its variable is unset. A `write: false` row names a variable that its package reads at call time, so the playbook and the guard list it, and `Product.Runtime` writes nothing for it.
- **A product that reads a declared variable by hand is told** (`platform/FR-326`). The wiring findings report each read of a declared variable in a product's `config/*.exs`. A finding names the package row that already writes the setting. It is a warning; nothing refuses.
- **The payments installer writes no environment reads into a product** that applies `Lagrange.Product.Runtime.config/2`. The rows cover what it wrote.
- **Adoption.** Axonn deletes every read the finding names, plus `Axonn.Environment`. Its product-only variables become rows of its own extension. Reelsberry does the same for its `REELSBERRY_*` settings and deletes its `present` helper.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`:
  - the read guard covers every variable;
  - rows gain per-environment defaults and listed-only rows;
  - the wiring findings name a product's hand read of a declared variable.

## Impact

- `lagrange_kernel`:
  - `Lagrange.Product.Names` and `Lagrange.Product.Runtime` gain `default_in:` and `write: false`;
  - `Lagrange.Product.Wiring` gains the hand-read finding;
  - `Lagrange.Platform.Kernel.config_keys/0` gains the Telegram and Unisender Go rows;
  - the guard in `test/lagrange/config_keys_cover_reads_test.exs` widens.
- `lagrange_payments`:
  - new `LagrangePayments.Extension`, listed under `always:`, with rows only;
  - `mix lagrange_payments.install` stops appending `System.get_env` reads to a product's `runtime.exs`.
- `lagrange_engine`: `Lagrange.Engine.Kernel` rows for `OTEL_EXPORTER_OTLP_ENDPOINT` and the `:opentelemetry` exporter, plus a boot warning for a set `OTEL_TRACES_EXPORTER`.
- `lagrange_hosting`:
  - the gateway socket row falls back to `$XDG_RUNTIME_DIR/ex-sandbox/gateway.sock`;
  - the `:ex_sandbox, :beam` slice and limits, `sandbox_memory_low_mb`, `verify_host_preconditions` and the launch limit become `default_in: [prod: ...]` rows;
  - the platform origins row joins `PHX_HOST`.
- `lagrange_host`: the generated playbook lists the new rows' variables (`deployment/FR-122`), and nothing else changes.
- Axonn, once it takes the pin:
  - deletes the hand reads from `config/runtime.exs`, `apps/axonn/lib/axonn/environment.ex` and its registration in `product.ex`;
  - its own variables (`EXA_API_KEY`, `PEXELS_API_KEY`, `UNSPLASH_ACCESS_KEY`, `REFERO_API_TOKEN`, `POLY_PIZZA_API_KEY`, `AXONN_CAPTURE_SLOTS`, `AXONN_SALES_CONTACT_URL`, `AXONN_SANDBOX_DEFAULT_ALLOWLIST`, `AXONN_INTEGRATION_STRIPE`) become rows of one Axonn extension.
- Reelsberry, once it takes the pin: `config/runtime.exs` keeps only the line that applies `Product.Runtime`, and `Reelsberry.Previz.Extension` (or a sibling) declares the `REELSBERRY_*` rows.

## Non-Goals

- **Renaming variables hosts already set.** `TELEGRAM_BOT_TOKEN`, `STRIPE_SECRET_KEY`, `AMERIABANK_*` and `OTEL_*` keep their names, since `deployment/FR-122` allows a name the ecosystem already uses.
- **`DNS_CLUSTER_QUERY`.** `DNSCluster` is a child Axonn starts and records as a departure; it is not a platform setting.
- **The mailer's boot checks and the `.env` loader.** `platform/FR-226` and `FR-227` in `let-extensions-contribute-routes-and-setup` already hold them; Axonn's `axonn@3c750c545:config/runtime.exs:163-215` and `:426-452` go in this change's adoption.
- **Endpoint ports and URLs for the extra endpoints** (`FRAME_PORT`, `GALLERY_PORT`, `INTERNAL_PORT`, `ADMIN_PORT`). They belong to `declare-a-products-live-sessions-and-endpoints`.
- **A row DSL for settings derived from several variables.** A row's `parse` already reads other variables through `Lagrange.Env`, as `Lagrange.Hosting.SandboxSettings` does.

## Evidence

- **Axonn `config/runtime.exs`**
  - `:6` applies `Lagrange.Product.Runtime.config(Axonn.Product, config_env())`.
  - It reads 68 variable names through `System.get_env` or `fetch_env`. Of these, 45 are declared by a Lagrange row at main, all 43 names in `Axonn.Environment`'s `@renames` among them.
  - Reads with no row:
    - `:30` `TELEGRAM_BOT_TOKEN`;
    - `:297-299` `AMERIABANK_CLIENT_ID`, `AMERIABANK_USERNAME`, `AMERIABANK_PASSWORD`;
    - `:315` `STRIPE_SECRET_KEY`;
    - `:429` `UNISENDER_GO_API_KEY`;
    - `:613-616` `XDG_RUNTIME_DIR`, the gateway socket fallback;
    - `:668` and `:674` the OTEL variables.
  - `:204-223` joins `PHX_HOST` into the platform origins and raises on an empty set. Hosting's `platform_origins` row (`packages/lagrange_hosting/lib/lagrange/hosting/extension.ex:211-215`) reads `LAGRANGE_PLATFORM_ORIGINS` alone.
  - `:560-573` hand-writes the production `:ex_sandbox, :beam` slice, `oom_score_adjust`, `memory_high_ratio`, `size_vm_to_cpu` and `swap_max_mb`, plus hosting's `sandbox_memory_low_mb`, `verify_host_preconditions` and the launch limit.
- **Axonn `axonn@3c750c545:apps/axonn/lib/axonn/environment.ex:11-55`** declares 43 rows with `parse: &no_config/1`. Its moduledoc says they exist because `runtime.exs` reads each one.
- **Reelsberry `config/runtime.exs`**
  - `:3` applies `Product.Runtime`.
  - `:18-23` re-implements the blank-as-unset rule as a `present` helper.
  - `:26-70` read the `REELSBERRY_*` settings through it.
- **Lagrange**
  - `Lagrange.Product.Runtime.read/1` (`packages/lagrange_kernel/lib/lagrange/product/runtime.ex:36`) already honours `former:` and treats a blank value as unset.
  - `packages/lagrange_kernel/test/lagrange/config_keys_cover_reads_test.exs` checks `LAGRANGE_*` names only.
  - `lagrange_payments.install.ex:174-199` appends `System.get_env("STRIPE_SECRET_KEY")`, the YooKassa and the Ameriabank reads.
  - `Lagrange.Mailer.UnisenderGo.Credential` (`packages/lagrange_kernel/lib/lagrange/mailer/unisender_go/credential.ex:28`) reads its key itself.
  - `Lagrange.Accounts.Notification.Telegram.register/0` (`packages/lagrange_kernel/lib/lagrange/accounts/notification/telegram.ex:92`) names `TELEGRAM_BOT_TOKEN` in its error, but no row declares it.
- **Axonn's read-config lane, 2026-11-21** (`axonn@lane/read-config-and-routes-through-extensions`, its design D1 and tasks 1.2, 1.3 and 2.6). It deleted every `runtime.exs` re-read a framework row covers; these reads stay in Axonn until a row holds them:
  - five `Axonn.Environment` rows stay because the framework row reads the variable but carries no `former:`: `AXONN_BROWSER_ROOT`, `AXONN_SANDBOX_GATEWAY_SOCKET`, `AXONN_SANDBOX_MECHANISMS`, `AXONN_SANDBOX_PREWARM` and `AXONN_SANDBOX_TOOLCHAIN`;
  - hosting's tenant database: `maintenance_database: "postgres"`, the dev and test port defaults (5434 and 5432, with the `LAGRANGE_TEST_DB_*` fallbacks), and `Lagrange.Hosting.Credentials`' `host_from_sandbox` for a socket dir;
  - the production `:beam` slice (`<app>-sandbox.slice`, the OOM score) and `AXONN_SANDBOX_DEFAULT_ALLOWLIST`;
  - the endpoint's `server: true` in a release, which no row writes, so `runtime.exs` keeps `config :axonn_web, AxonnWeb.Endpoint, server: true`.

## Consumers

- `config/runtime.exs` in Axonn reads each of these settings by hand today, and `apps/axonn/lib/axonn/environment.ex` lists them for the playbook.
  Cost: about twenty rows across four packages, two row options and one wiring finding.
  Escape hatch: a product's `config/runtime.exs` can still set any key after the `Product.Runtime` line, and the later `config` wins. The finding only warns.
- `config/runtime.exs` in Reelsberry re-implements the blank rule for its own settings, which become rows of its own extension.
