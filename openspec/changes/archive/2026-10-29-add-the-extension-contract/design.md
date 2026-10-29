## Context

A contract already exists, but nothing names it:

- Each package has a `Config` module with `jobs/0`, and its contexts have
  `crontab/0` (`platform_config.ex:45-63`).
- Supervisors are named by hand, and axonn filters by capability
  (`application.ex:30` `@hosting_queues`).
- A product lists every package's Ash domains again. axonn has
  `config/config.exs:271-282`. Reelsberry has `config/config.exs:55`.
- A product lists migration layers in `migration_apps`
  (`platform_migrations.ex:26`, Reelsberry `config/config.exs:52`).
- A product lists tenant content in `tenant_content_domains`
  (`tenancy/content.ex:168`).
- Reelsberry calls no billing code, yet it runs billing's crons. Metering
  forces it to set a deidentification key (`runtime.exs:52`).

The v1 options each proposed their own registry:

- O-1A, product self-registration;
- O-2A, a shared tree in `lagrange_platform`, which the dependency
  direction makes impossible;
- O-3A, route macros.

## Target architecture: kernel plus extensions

This is checked against the dependency matrix inside `lagrange_platform/lib`,
counted with `git grep` per service directory.

**Kernel: always runs and is never registered.**

- `tenancy`, `accounts`, and with them `passkeys` and `operators`:
  - accounts names Passkeys 9 times and Operators 4 times;
  - operators names Accounts 17 times and Passkeys 17 times;
  - billing audits through `Operators.record_audit_event`
    (`request_at_provider.ex:79`);
  - the asset policy checks `ActorIsOperatorAccount` (`asset.ex:109`);
  - engine, model access and observability name Operators.

  So operator identity is kernel. Only the admin UI is optional.
- `mailer`: accounts names it 9 times, for sign-in mail.
- inbound webhooks: accounts' Telegram updates implement
  `Webhooks.Inbound`, and payments use them.
- `effects`, repo, migrations, DB roles, release, drain, serving, config,
  `lagrange_resource`, `lagrange_observability`. Observability has 2
  migrations and its workers.
- `lagrange_engine`: 82 migrations and 22 workers. Every product runs
  flows. The sketch missed it.
- `metering`:
  - billing names it 7 times;
  - the AI gateway and model-access consumption record through it;
  - both products use model access.

  An opt-out would serve no product.

**Extensions a product registers. Each carries runtime state.**

- `billing` with `lagrange_payments`. It requires `:metering`. Reelsberry
  opts out.
- `lagrange_model_access` with `lagrange_ai`: 13 migrations, 2 workers,
  5 resources. Both products register it today.
- `storage` with `assets`. Assets names Storage 31 times, so they are one
  extension. Both products register it.
- `lagrange_admin_kit`: routes and admin pages only. It has no children
  and no migrations.
- app hosting with routing (`extract-app-hosting`), axonn only.

**Libraries, not extensions.** `lagrange_browser`, `lagrange_media`,
`lagrange_canvas`, `lagrange_fonts` and `lagrange_site` start no process.
None of them has a resource, migration, worker or route. A dependency is
their opt-in, and registration would add a ceremony with nothing behind
it.

**Product contexts in axonn.**

- `hosting` (137 files) and `routing` (34 files) are generic and move.
  Routing holds domains, the edge proxy and the authorization records
  hosting serves.
- `build` (40 top-level entries) is axonn's builder: prompts, briefing,
  acceptance and run plans. It names `Axonn.Design` 86 times. It stays a
  product context.
- `design` and `studio` stay product.

## Goals / Non-Goals

**Goals:**

- One place where a package states what it adds.
- The product chooses the set, and the boot checks the set.
- The scattered registration keys become derived:
  - `ash_domains` lists repeated per package;
  - `migration_apps`;
  - `tenant_content_domains`;
  - axonn's capability filters.

**Non-Goals:**

- Ordering migrations across packages. Each package keeps its own priv
  path, in dependency order.
- Extensions reading OS env. The product's `runtime.exs` maps env to
  config (`read-config-not-os-env`).

## Decisions

- **The package side is a behaviour, not a Spark DSL.** Each callback
  returns data a package already computes. Optional callbacks default to
  empty. The callbacks are those the code has a list for today:

  | callback | replaces |
  |---|---|
  | `children/1` | hand-written supervisor children |
  | `queues/0` | `Config.jobs/0` |
  | `crontab/0` | the context crontabs |
  | `routes/0` | hand-mounted `/webhooks`, auth and admin scopes |
  | `ash_domains/0` | repeated `ash_domains` |
  | `migrations_path/0` | `migration_apps` |
  | `tenant_content/0` | `tenant_content_domains` |
  | `provides/0`, `requires/0` | capability filters |
  | `boot_checks/0` | the boot-check list |
  | `config_keys/0` | a `Spark.Options` schema per key, validated at boot |

- **Dropped from the sketch, because the code has no list behind them:**
  - telemetry catalog: 31 `:telemetry.execute` sites in 28 files, and no
    registry;
  - runtime health checks: there is no registry, and `boot_checks` covers
    start-up;
  - test-kit fixtures: they are modules the test kit exports;
  - CHANGELOG, skill doc and spec namespace: these are package files.
    `mix lagrange.gen.extension` scaffolds them, and the existing gates
    check them.
- **Ash keeps reading `ash_domains` from app env** in its mix tasks. The
  boot check compares that list with the registered extensions'
  `ash_domains/0` and names the difference.
- **Extension modules are `<Package>.Extension`.** `Lagrange.Billing` is an
  Ash domain (`billing/billing.ex`, `use Lagrange.Domain`) and cannot also
  be the behaviour's module, so each extension is its own module:
  `Lagrange.Billing.Extension`, `Lagrange.ModelAccess.Extension`,
  `Lagrange.Storage.Extension`, `LagrangeAdminWeb.Extension` and
  `Lagrange.Hosting.Extension`.
- **The product side is a Spark section.** `extensions do extension
  Lagrange.Billing.Extension end` goes in `Lagrange.Product`. With no
  section the default set is what `children/3` starts today
  (`platform_application.ex:64-93`): billing, model access and storage
  (billing joins the set in `register-billing-as-an-extension`; until then
  it runs as kernel). The
  admin kit and hosting are never in the default set, so a product gains
  neither by upgrading. An empty section runs the kernel only. Naming one
  extension twice fails to compile.
- **Cross-extension calls go through ports.** The consumer declares a
  behaviour, the provider implements it, and the product's declaration
  wires them. Boundary checks the edges. The precedents are
  `platform_ports/hosting.ex` and `Lagrange.Hosting.Product` in
  `extract-app-hosting`.
- **Folding beats three registries.** With separate O-1A, O-2 and O-3A, a
  package that adds a child, a queue and a route registers three times.
  One contract means one registration. `children/3` becomes a fold.
- **The first users are the platform's own services, and hosting is the
  acceptance test** (`extract-app-hosting`).

## Reuse record

- `Config.jobs/0` and each context's `crontab/0` become callbacks.
- The `Lagrange.Product` Spark DSL gains the section and its verifier.
- `children/3` and `oban_config/2` keep their names and become folds.
- `LagrangeAdminWeb.Router.admin_routes` is the route pattern.
- `Lagrange.Generators` patterns serve `mix lagrange.gen.extension`.
- Rejected: `:included_applications`, which has no queues and no routes.
- Rejected: a runtime registry, which adds state and gains nothing at
  compile time.

## Enforcement

- The verifier, at compile time, grades FR-072/S3.
- Boot checks grade FR-072/S4 and S5, and FR-410/S2.
- Tests keyed to each scenario.

## Risks / Trade-offs

- **Observability joins the kernel prefix.** `Platform.Application` does
  not start it. axonn starts it by hand (`application.ex:87`), and
  Reelsberry not at all.
- **Child order matters.** Mitigation: the kernel prefix is fixed, and
  extensions follow in registration order. A test compares axonn's
  started-child order before and after.
- **Route paths could collide.** Mitigation: Phoenix reports duplicate
  routes at compile time.
- **A product drops an extension with jobs still queued.** Its queue stops,
  so `available` jobs wait and are not discarded; registering it again runs
  them. The boot logs one warning per non-empty unregistered queue.
- **`ash_domains` in app env and the registered set differ during the
  one-pin window.** The boot logs a warning naming the difference and does
  not stop: Ash's mix tasks still read app env, and refusing the boot over
  a list the platform derives would harm no one it protects.
- **A `config_keys/0` schema rejects a value.** The boot stops naming the
  extension, the key and the `Spark.Options` error; a serving release with
  a malformed key would fail its first request instead.

## Migration Plan

1. Land the contract, with billing, model access and storage registered by
   default. Products change nothing. Rollback: revert the pin; no stored
   data changes.
2. `extract-app-hosting` stage 1 is the acceptance test.
3. `register-billing-as-an-extension` makes billing opt-in.
4. The products declare their sets and delete their duplicated keys.

## Open Questions

Resolved by the user, 2026-10-29, taking the recommended option:

- `routes/0` returns a quoted scope, which a router macro in the product
  expands. A `forward` would put an extension's LiveViews behind a second
  router, where the product's verified routes and `live_session` hooks do
  not reach them.
