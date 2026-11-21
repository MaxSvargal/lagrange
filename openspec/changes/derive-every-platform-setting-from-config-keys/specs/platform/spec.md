## ADDED Requirements

### Requirement: `platform/FR-324` — every variable a runtime package reads has a row in that package

Every environment variable that a runtime package reads in `lib`, outside `lib/mix/` and outside a `quote`, SHALL be declared by a `config_keys` row of an extension that package ships. This SHALL hold whatever the variable's prefix. The only exceptions SHALL be the process and tool names the guard lists. The kernel SHALL declare the Telegram bot token and the Unisender Go key and endpoint. Payments SHALL declare its providers' secrets. The engine SHALL declare the OTLP endpoint that turns tracing on: in `:prod`, a set endpoint SHALL turn tracing on when `LAGRANGE_TRACING` is unset, and `LAGRANGE_TRACING=0` SHALL keep it off. Hosting SHALL declare the gateway socket's fallback and its production sandbox limits. A product SHALL need no read of its own for any of them.

#### Scenario: an undeclared non-prefixed read fails the suite {#platform/FR-324/S1}
- **GIVEN** a runtime package `lib` file that reads `ACME_SECRET` and no extension that declares it
- **WHEN** the kernel's suite runs
- **THEN** a test fails naming `ACME_SECRET`, the file and the line

#### Scenario: payment secrets reach the provider with no product read {#platform/FR-324/S2}
- **GIVEN** a product whose `config/runtime.exs` holds only the `Product.Runtime` line, with `STRIPE_SECRET_KEY` and `AMERIABANK_CLIENT_ID` set
- **WHEN** `Lagrange.Product.Runtime.config(product, :prod)` runs
- **THEN** it writes `:lagrange_payments` `secret_key` and `ameriabank: [client_id: ...]` with those values, merged with the billing rows' `ameriabank` options

#### Scenario: the platform origins include the platform host {#platform/FR-324/S3}
- **GIVEN** `PHX_HOST=studio.example.com` and no `LAGRANGE_PLATFORM_ORIGINS`
- **WHEN** `Lagrange.Product.Runtime.config(product, :prod)` runs for a product with hosting registered
- **THEN** hosting's `platform_origins` is `["studio.example.com"]`

#### Scenario: an OTLP endpoint alone turns tracing on in production {#platform/FR-324/S4}
- **GIVEN** `OTEL_EXPORTER_OTLP_ENDPOINT=http://collector:4318` and no `LAGRANGE_TRACING`
- **WHEN** `Lagrange.Product.Runtime.config(product, :prod)` runs
- **THEN** it writes `Lagrange.Tracing` `enabled: true` and the `:opentelemetry` exporter with that endpoint

#### Scenario: the tracing switch overrides the endpoint {#platform/FR-324/S5}
- **GIVEN** `OTEL_EXPORTER_OTLP_ENDPOINT=http://collector:4318` and `LAGRANGE_TRACING=0`
- **WHEN** `Lagrange.Product.Runtime.config(product, :prod)` runs
- **THEN** `Lagrange.Tracing` `enabled` is `false`

### Requirement: `platform/FR-325` — a row holds a per-environment default, or is listed without being written

A `config_keys` row with `default_in: [env: value]` SHALL be written with `value` in that environment when neither its variable nor a former name is set, and SHALL NOT be written in any other environment. A row with `write: false` SHALL appear in the name table, the generated playbook and the guard. `Lagrange.Product.Runtime.config/2` SHALL write nothing for it.

#### Scenario: a production default with no variable {#platform/FR-325/S1}
- **GIVEN** hosting registered and no `LAGRANGE_SANDBOX_SLICE`
- **WHEN** `Lagrange.Product.Runtime.config(product, :prod)` and `config(product, :dev)` run
- **THEN** the first writes `:ex_sandbox` `beam: [slice: "<app>-sandbox.slice", ...]`, and the second writes no `:ex_sandbox` key

#### Scenario: a listed-only row {#platform/FR-325/S2}
- **GIVEN** `UNISENDER_GO_API_KEY` set
- **WHEN** `Lagrange.Product.Runtime.config(product, :prod)` runs and the playbook is generated
- **THEN** no app env holds the key, and the playbook writes `UNISENDER_GO_API_KEY`

### Requirement: `platform/FR-326` — a product's hand read of a declared variable is reported

The wiring findings SHALL report each call in a product's `config/*.exs` that reads, by a literal name, a variable or former name that an installed extension's row declares. The finding SHALL name the file, the line, the variable, and the extension and setting whose row writes it. It SHALL NOT stop compilation, the boot or the upgrade.

#### Scenario: a hand-read secret {#platform/FR-326/S1}
- **GIVEN** a fixture product whose `config/runtime.exs` has `System.get_env("TELEGRAM_BOT_TOKEN")` on line 12
- **WHEN** `Lagrange.Product.Wiring.findings/1` runs over it
- **THEN** one finding names `config/runtime.exs`, line 12, `TELEGRAM_BOT_TOKEN`, `Lagrange.Platform.Kernel` and `Lagrange.Accounts.Notification.Telegram` `bot_token`

#### Scenario: a product's own variable {#platform/FR-326/S2}
- **GIVEN** the same product reading `ACME_OWN_SETTING`, which no installed extension declares
- **WHEN** `Lagrange.Product.Wiring.findings/1` runs over it
- **THEN** it reports nothing for that read
