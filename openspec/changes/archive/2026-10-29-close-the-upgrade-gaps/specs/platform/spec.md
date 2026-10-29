## MODIFIED Requirements

### Requirement: `platform/FR-079` — a product knows the framework checkout only to resolve its dependencies

A product SHALL name the framework checkout only where its `mix.exs` files
resolve path dependencies. Those files SHALL resolve it in one private
function, `LAGRANGE_PATH` else the default checkout. A product SHALL NOT
evaluate a `lagrange.exs` file, import a package's `config/*.exs` file, or
name a package's migrations directory. Code outside `mix.exs` and config
that needs the checkout, in a project that reaches `lagrange_kernel`, SHALL
call `Lagrange.Product.framework_root/0`. Package defaults SHALL live in the
package. A test helper SHALL take the framework's migrations from
`LagrangeTestKit.migration_paths/0`. `lagrange_kernel.upgrade` SHALL move a
product from the old layout to this one, rewriting each evaluation of
`lagrange.exs` in any source file. It SHALL keep `lagrange.exs` while a
source still names it, and report each such place, and it SHALL list each line of prose (a
Markdown, YAML or text file, or a source comment) that names `lagrange.exs`,
by file and line, without blocking or rewriting it. Of the keys the package imports
gave the product, it SHALL write only the product-owned keys the product
does not set itself, with the values the imports gave, into the product's
config file, or into an environment's file when only some environments had
them. A package's `ash_domains` row SHALL be written for each environment in
which the product reaches the package, with the package's own value. A package's own suite wiring (its test repo's connection, its
fixtures, its `AXONN_*` reads) SHALL stay in the package.

#### Scenario: a fresh starter knows no checkout {#platform/FR-079/S1}
- **WHEN** the starter is generated with `--packages`
- **THEN** `Lagrange.Product.Wiring.findings/1` reports nothing, and its `mix.exs` resolves the packages through `lagrange/1`

#### Scenario: the upgrade moves a product off the old layout {#platform/FR-079/S2}
- **WHEN** `lagrange_kernel.upgrade` runs on a product shaped like Reelsberry: it has `lagrange.exs`, imports package config files per environment and lists package migration directories
- **THEN** `lagrange.exs` is gone, no file evaluates it, each environment keeps the product-owned values the imports gave, `config/config.exs` names no `AXONN_` variable and no package test repo or fixture, the test helper calls `LagrangeTestKit.migration_paths/0`, and the findings are empty

#### Scenario: a reintroduced config import is caught {#platform/FR-079/S3}
- **WHEN** a product's config imports a package's `config/*.exs` again
- **THEN** `Lagrange.Product.Wiring.findings/1` names that file and line

#### Scenario: a source the upgrade cannot rewrite keeps the file {#platform/FR-079/S4}
- **WHEN** `lagrange_kernel.upgrade` runs on a product with a source that builds the path to `lagrange.exs` and reads it
- **THEN** `lagrange.exs` stays, and `Lagrange.Product.Wiring.findings/1` names that source's file and line

#### Scenario: a domain reached only in test keeps its row {#platform/FR-079/S5}
- **WHEN** `lagrange_kernel.upgrade` runs on a product with an app that depends on `lagrange_model_access`, which reaches `lagrange_observability` only in test
- **THEN** the test environment's `:lagrange_observability, :ash_domains` is `[Lagrange.Observability]`, and production sets none

#### Scenario: prose naming the file is listed and left alone {#platform/FR-079/S6}
- **WHEN** `lagrange_kernel.upgrade` runs on a product whose README, `openspec/config.yaml` and a source comment name `lagrange.exs`
- **THEN** `Lagrange.Product.Wiring.prose_findings/1` names each file and line, `findings/1` is empty, and the README is unchanged

### Requirement: `platform/FR-080` — a pin bump rewrites the product's old framework names

`mix lagrange.upgrade` across the commit that retires the `axonn` names
SHALL rewrite the product's framework-owned names to their `lagrange`
names: the `services.env` keys, the `axonn_*` variables under
its Ansible tree, the host script variables in its host env files, the
release-commit variable in `mix.exs`, the Caddyfile's framework
variables, and the framework's uppercase names (host variables, accounts,
Caddy names, the release commit and the pin keys) and the `axonn-lima` and
`axonn-molecule-host` instance names in its Ansible `.yml`, `.yaml`, `.j2`
and `.ini` files, inside Jinja expressions that hold braces or quotes. It SHALL leave the generated-app variables (`AXONN_DB_*`,
`AXONN_AI_*`, `AXONN_SECRET_KEY_BASE`, `AXONN_PREVIEW_FRAME_ANCESTORS`), the
escrow keys and a product's own names unchanged, and change nothing on
a product that already holds the new names.

#### Scenario: one upgrade moves the product's copy {#platform/FR-080/S1}
- **WHEN** the kernel's upgrader runs over a product whose `services.env` sets `AXONN_POSTGRES_VERSION` and whose inventory sets `axonn_release_name`
- **THEN** they read `LAGRANGE_POSTGRES_VERSION` and `lagrange_release_name`, and `AXONN_DB_HOST` is unchanged

#### Scenario: a second run changes nothing {#platform/FR-080/S2}
- **WHEN** the upgrader runs again over the rewritten product
- **THEN** no file changes

#### Scenario: uppercase framework names in Ansible move, frozen names stay {#platform/FR-080/S3}
- **WHEN** the upgrader runs over a playbook that reads `AXONN_SERVE_USER`, `AXONN_DB_HOST`, `AXONN_SANDBOX_DB_PASSWORD`, a `regex_findall('(?m)^(AXONN_...')` and a dict literal holding `axonn_release_name`, a `.j2` template and a Molecule file naming `axonn-lima`
- **THEN** the framework names read `LAGRANGE_` and `lagrange_`, the instance is `lagrange-lima`, and `AXONN_DB_HOST` and `AXONN_SANDBOX_DB_PASSWORD` are unchanged

### Requirement: `platform/FR-072` — a package contributes to a product through one extension contract

A package SHALL add supervised children, job queues, scheduled jobs,
capabilities, migrations and boot checks to a product only through the
extension contract, and a product SHALL run exactly the extensions its
declaration registers, the platform's services by default. A child, queue
or schedule whose extension requires a capability the product does not
hold SHALL NOT start. Two extensions declaring the same queue with
different limits, or claiming the same capability, SHALL stop the boot
naming both. An extension that requires a capability no registered
extension provides SHALL stop the boot naming the extension and the
capability. Kernel services, and the extensions an installed package's
application env lists under `always:`, SHALL always run and SHALL NOT be
registered. With no `extensions` section the registered set SHALL be the
extensions the installed packages' application env lists under `default:`,
ordered by application (billing, model access and storage when those three
are installed); an empty section SHALL register none. A declared section that leaves out
a default extension SHALL log one warning naming it, unless the section
names it under `leaves_out`. The kernel's code
SHALL name no package that contributes through this contract.

#### Scenario: a registered extension starts {#platform/FR-072/S1}
- **WHEN** a product registers an extension declaring a child and a queue
- **THEN** the release starts both after the core children

#### Scenario: an unheld capability starts nothing {#platform/FR-072/S2}
- **WHEN** an extension's queue requires `:app_hosting` and the product does not hold it
- **THEN** the queue does not start, and the product's other queues do

#### Scenario: a module that is not an extension does not compile {#platform/FR-072/S3}
- **WHEN** a product's `extensions` section names a module that does not implement the contract
- **THEN** compilation fails naming the module and the declaring file

#### Scenario: conflicting queues stop the boot {#platform/FR-072/S4}
- **WHEN** two registered extensions declare `:maintenance` with limits 1 and 5
- **THEN** the boot stops naming both extensions and the queue

#### Scenario: a missing required capability stops the boot {#platform/FR-072/S5}
- **WHEN** a product registers a fixture extension that requires `:fixture_capability` and no registered extension provides it
- **THEN** the boot stops with one message naming the fixture extension and `:fixture_capability`

#### Scenario: no section runs today's set, an empty section the kernel only {#platform/FR-072/S6}
- **WHEN** one product declares no `extensions` section and another declares an empty one
- **THEN** the first starts the billing, model access and storage children and queues, as `children/3` does today
- **AND** the second starts only the kernel prefix, the engine and the kernel services

#### Scenario: an extension named twice does not compile {#platform/FR-072/S7}
- **WHEN** a product's `extensions` section names `Lagrange.Billing.Extension` twice
- **THEN** compilation fails naming the module and the declaring file

#### Scenario: an invalid extension config key stops the boot {#platform/FR-072/S8}
- **WHEN** an extension's `config_keys/0` declares `rates` as a string and the product sets it to a list
- **THEN** the boot stops naming the extension, the key and the expected type

#### Scenario: a stale `ash_domains` list warns and boots {#platform/FR-072/S9}
- **WHEN** a product's `ash_domains` app env omits a domain a registered extension declares
- **THEN** the release boots
- **AND** logs one warning naming the missing domain and the extension

#### Scenario: an unregistered extension's queued jobs wait {#platform/FR-072/S10}
- **WHEN** a product stops registering an extension while jobs sit `available` on its queue
- **THEN** those jobs are neither run nor discarded
- **AND** the boot logs one warning naming the queue and its job count

#### Scenario: the installed packages name the default set and the always-running layers {#platform/FR-072/S11}
- **WHEN** storage's application env lists no extension, billing's lists a fixture extension under `always:`, and the product declares no `extensions` section
- **THEN** the registered set is model access alone
- **AND** the fixture extension's child and the engine start unregistered

#### Scenario: a default left out on purpose is not warned about {#platform/FR-072/S12}
- **WHEN** a product's `extensions` section registers model access and names `Lagrange.Billing.Extension` under `leaves_out`
- **THEN** the boot warns about no billing extension, still warns about storage, and starts no billing queue
