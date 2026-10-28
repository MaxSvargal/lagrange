## Why

What a package adds to a running product is wired by hand. `children/3`
lists each supervisor (`model_access/platform_application.ex:64-93`).
`oban_config/2` merges `Lagrange.Platform.Config.jobs/0` and
`Lagrange.Engine.Config.jobs/0` (`:29-48`). The platform crontab
concatenates each context's `crontab/0` (`platform_config.ex:59-61`).
Products copy the platform's routes into their routers (axonn
`router.ex:93-194`). axonn filters children, queues and crons by capability
with its own lists (`application.ex:30,123-161`). The user decided that
packages may later leave as extensions, so the framework needs one seam
before the first one does. This change folds v1's O-1A, O-2 and O-3A into
that seam.

Depends on: `check-the-product-at-boot` (boot checks),
`give-platform-sweeps-their-own-queue` (queues owned by their package).

## What Changes

- **`Lagrange.Extension`**, a behaviour with optional callbacks:
  `children/1`, `queues/0`, `crontab/0`, `routes/0`, `ash_domains/0`,
  `migrations_path/0`, `tenant_content/0`, `provides/0`, `requires/0`,
  `boot_checks/0` and `config_keys/0`. It is compile-time only and has no
  runtime registry.
- **Kernel plus extensions.** These always run and are never registered:
  - tenancy, accounts, passkeys and operators;
  - mailer, inbound webhooks and effects (the outbox after
    `rename-effects-to-outbox`);
  - metering;
  - engine, resource, observability, and release and serving.

  Billing with payments, model access with AI, storage with assets, the
  admin kit and app hosting are extensions. Browser, media, canvas, fonts
  and site stay libraries.
- **Scattered keys become derived.** Repeated `ash_domains`,
  `migration_apps` and `tenant_content_domains` are read from the
  registered set, with the old keys as a one-pin fallback.
- **`mix lagrange.gen.extension`** scaffolds a package with the behaviour,
  CHANGELOG, usage rules and spec namespace.
- **`extensions` section in `Lagrange.Product`.** The product names the
  extensions it runs, each a `<Package>.Extension` module. A verifier
  refuses a module that does not implement the behaviour, and a module named
  twice, naming the file. With no section the default set is billing, model
  access and storage, what `children/3` starts today; an empty section runs
  the kernel only. The admin kit and hosting are never default.
- **Folds.** `children/3`, `oban_config/2` and the crontab fold over the
  registered set, after a fixed core of repo, PubSub, TaskSupervisor and
  Oban. A child, queue or cron whose extension declares a capability the
  product does not hold is not started. This replaces axonn's lists.
- **`lagrange_routes/0`**, a router macro. It mounts every registered
  extension's routes: auth, organizations, invitations, inbound webhooks and
  the admin. The boot check confirms that each declared inbound source has a
  mounted route.
- **First users:** the kernel's services and the platform extensions. Each
  turns its existing `jobs/0` and `crontab/0` into callbacks.

## Non-Goals

- A runtime plugin system, hot loading or a registry process.
- Extracting hosting. That is `extract-app-hosting`, which depends on this
  change.
- Product self-registration through `use Lagrange.Product, otp_app:` (v1
  O-1A). `product:` stays one config line, and the boot check catches a
  missing one.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-072`. A package adds children, queues,
  crons, capabilities, migrations and boot checks through one contract the
  product registers.
- `web-shell`: adds `web-shell/FR-410`. One router macro mounts every
  registered extension's routes.

## Impact

`packages/lagrange_model_access/lib/lagrange/model_access/platform_application.ex`,
`packages/lagrange_platform/lib/lagrange/product/dsl.ex`, each platform
context's crontab and jobs, the web kit router module and the admin kit's
`admin_routes`. axonn (`register-hosting-as-an-extension`) and Reelsberry
(`register-the-product`) take the folds.

## Consumers

- axonn: `apps/axonn/lib/axonn/application.ex` filters children, queues and crons by capability, and `apps/axonn_web/lib/axonn_web/router.ex` mounts the platform routes by hand.
- Reelsberry: it needs the same routes for `start-a-flow-from-the-shell` and has no `/webhooks` mount today.

Cost: one behaviour, one DSL section and verifier, one router macro.
Escape hatch: a product registers its own extension module, or leaves one out of `extensions` and starts what it needs by hand.
