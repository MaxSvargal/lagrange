## ADDED Requirements

### Requirement: `platform/FR-224` — setup runs the registered extensions' steps

A release's setup SHALL run the kernel's steps, then each registered extension's declared setup steps in registration order, with the product's own extension last, and SHALL report each step by name as `ok`, `skipped` or `FAILED`. A step name that two extensions declare SHALL stop setup before any step runs. The host's setup units SHALL run the framework's setup unless the product names its own module.

#### Scenario: framework seeds run without a product module {#platform/FR-224/S1}
- **GIVEN** a product with model access and billing registered and no `Release` module
- **WHEN** the setup unit runs
- **THEN** it prints `setup: migrate ok`, `setup: seed_plan_caps ok` and `setup: seed_billing_plans ok`, in that order

#### Scenario: a duplicate step name {#platform/FR-224/S2}
- **GIVEN** two registered extensions that both declare a step named `seed`
- **WHEN** setup runs
- **THEN** it halts with status 1 naming both extensions, and no step has run

### Requirement: `platform/FR-225` — an extension declares its operator commands

An extension MAY declare operator commands, each a name, a function and a one-line summary. `mix lagrange.op NAME` in development and the release's operator entry point SHALL run the declared function, print its result, and exit non-zero on error. An unknown name SHALL list the declared ones.

#### Scenario: a declared command runs in a release {#platform/FR-225/S1}
- **GIVEN** the accounts extension declares `telegram.register`
- **WHEN** the operator evaluates `Lagrange.Platform.Release.op("telegram.register", [])` in the release
- **THEN** the webhook is registered and the result is printed

#### Scenario: an unknown command {#platform/FR-225/S2}
- **WHEN** the developer runs `mix lagrange.op nope`
- **THEN** it exits non-zero listing the declared commands with their summaries

### Requirement: `platform/FR-226` — the mailer checks its configuration at boot

A production boot SHALL stop, naming what is missing, when no mailer adapter is configured or the configured adapter lacks its key. A boot in another environment SHALL log the same message and continue.

#### Scenario: production without a mail key {#platform/FR-226/S1}
- **GIVEN** a production release configured for the UnisenderGo adapter with no `UNISENDER_GO_API_KEY`
- **WHEN** it boots
- **THEN** the boot stops naming `UNISENDER_GO_API_KEY`

### Requirement: `platform/FR-227` — development reads the project's `.env`

A product that imports the framework's development env file SHALL have the variables of its project's `.env` set at config time, outside production, with a variable already set in the environment winning. In a git worktree without its own `.env`, the main checkout's `.env` SHALL be read.

#### Scenario: a worktree reads the main checkout's file {#platform/FR-227/S1}
- **GIVEN** a worktree with no `.env` and a main checkout whose `.env` sets `LAGRANGE_AI_ANTHROPIC_KEY`
- **WHEN** the developer runs `mix run -e 'IO.puts System.get_env("LAGRANGE_AI_ANTHROPIC_KEY") != nil'` in the worktree
- **THEN** it prints `true`

### Requirement: `platform/FR-228` — every variable a package reads has an owning row

Every `LAGRANGE_*` environment variable that the kernel or a package contributing `lagrange_extensions` reads through `System.get_env/fetch_env` or `Lagrange.Env.get/fetch`, in `lib` outside `lib/mix/` and outside a `quote`, SHALL be declared by an extension's `config_keys` row, except the suite and tooling switches the guard names: `LAGRANGE_PATH`, `LAGRANGE_DB_HOST`, `LAGRANGE_DB_PORT`, `LAGRANGE_INTEGRATION_CLI` and `LAGRANGE_TEST_DB_*`. The framework SHALL declare the endpoint's bind address, the sandbox database password and maintenance database, and the sandbox credential key. A product SHALL read none of them by hand.

#### Scenario: the bind address from the framework {#platform/FR-228/S1}
- **GIVEN** a product with no runtime config for its endpoint's address and `LAGRANGE_HTTP_BIND=127.0.0.1`
- **WHEN** it boots
- **THEN** the endpoint listens on `127.0.0.1` only

#### Scenario: an undeclared read fails the suite {#platform/FR-228/S2}
- **GIVEN** a package `lib` file that reads `LAGRANGE_NEW_THING` and no extension that declares it
- **WHEN** the kernel's suite runs
- **THEN** a test fails naming the variable, the file and the line

### Requirement: `platform/FR-229` — the framework exports a rehearsal copy

The framework SHALL export a product's database for a restore rehearsal with no product module, applying each registered extension's declared rewrites in order. The host's rehearsal unit SHALL call the framework's export unless the product names its own module.

#### Scenario: hosting's credentials are re-encrypted in the export {#platform/FR-229/S1}
- **GIVEN** a product with hosting registered and an application credential encrypted under the production key
- **WHEN** the rehearsal export runs with a rehearsal key
- **THEN** the exported credential decrypts under the rehearsal key and not under the production key

### Requirement: `platform/FR-230` — a renamed worker's queued jobs follow the rename

An extension MAY declare former worker names, each mapped to one of its own current modules. Setup and boot SHALL rewrite each job that is not yet complete and names a former worker to name its current module, so that no queued job fails for a renamed module.

#### Scenario: a queued job of a renamed worker runs {#platform/FR-230/S1}
- **GIVEN** an available job whose worker is a declared former name
- **WHEN** the release boots and the queue runs
- **THEN** the job runs as the current module and completes

### Requirement: `platform/FR-231` — hosting is the default hosting port

When lagrange_hosting is registered and the product configures no hosting port, the platform's hosting port SHALL resolve to hosting's own adapter. A port the product configures SHALL win.

#### Scenario: no product adapter {#platform/FR-231/S1}
- **GIVEN** hosting registered and no `Lagrange.Platform.Ports.Hosting` configured
- **WHEN** the platform asks the hosting port for an application's status
- **THEN** hosting's adapter answers
