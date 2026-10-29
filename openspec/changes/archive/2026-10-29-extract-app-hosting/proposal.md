## Why

Hosting generated applications lives entirely in axonn:
`apps/axonn/lib/axonn/hosting`, 137 files and about 23k lines, plus
`apps/axonn/lib/axonn/routing`, 34 files, and about 121 test files.
Lagrange has only the hosting port in `lagrange_model_access` and the
`:app_hosting` capability atom in `Lagrange.Product`. The user decided that
hosting becomes an extension a product registers. A second product that
hosts apps would otherwise have to copy axonn.

Depends on: `add-the-extension-contract` (registration, capability-held
queues, routes), `own-names-by-their-reader` (module and job names are
`Lagrange.*`), and `give-platform-sweeps-their-own-queue`.

## What Changes

- **A `lagrange_hosting` package that implements `Lagrange.Extension`.** It
  holds:
  - environments, deployments, BEAM sandboxes, slots and placements;
  - the publish pipeline;
  - per-application data stores, secrets and settings, and store
    snapshots and restore;
  - the per-application payment connection;
  - the AI gateway and its token;
  - reconcile, reap and status workers;
  - custom domains, the edge proxy client and the certificate gate (today
    `Axonn.Routing`).
- **A product port, `Lagrange.Hosting.Product`.** It covers the five places
  hosting calls the builder today:
  - the project's workspace (`publish/plan.ex:130`);
  - the preview (`gateway_backend.ex:13`);
  - project deletion (`project.ex:79`);
  - the generated app's build env (`application_env.ex:57`);
  - the completion probe (`probe.ex:8`).
- **Code that stays in axonn:**
  - the project resource and its Studio lifecycle;
  - the app spec, template and schema built from the design backend;
  - the outage notice copy and the renamed-worker shims;
  - every LiveView and controller.
- **A two-release name move.** Module names stored in `oban_jobs.worker` and
  `effect_runs.resource` move from `Axonn.Hosting.*` and `Axonn.Routing.*`
  to `Lagrange.Hosting.*`, as `20261028000000_move_framework_names` did.
- **`platform/FR-034`.** Hosting becomes an extension a product registers. It
  is still not a platform service.

## Non-Goals

- Renaming tables. Resources keep their `table` names.
- Moving the 21 existing hosting migrations. They stay as axonn history, and
  new ones go in the package.
- A second hosting backend, or hosting for Reelsberry.
- Changing what a tenant, their app's visitors or an operator see.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: `platform/FR-034` says hosting is an extension registered by
  the product that generates applications.

## Impact

The new package. Its dependencies are engine, platform, model_access,
payments and lagrange_gen. axonn moves the code out in
`register-hosting-as-an-extension`. Size: XL, in three stages (see design).

## Consumers

one (incubating)

Cost: one package, one product port with five callbacks.
Escape hatch: a product leaves the extension out of `extensions` and hosts nothing, or implements the hosting port itself.
