## Why

The owner, 2026-12-06 (translated): "Let's make a proposal and implement it. When tasks land, they deploy to staging right away, as soon as the agents hand in their work, not when everything waits for all the tests. Prepush is an asynchronous process: a task is done, it is on staging, and the tests are fixed in the background in parallel." Then: "Let's standardize and unify."

Staging needs an instance to deploy to, and a product has one instance per host today. Axonn's staging (`https://stage.axonn.io`) was installed by hand on the production host on 2026-12-02 (Axonn `ops/staging-temp/` at `afe2e9ef7`): its own account, paths, unit, env file, database, Caddy site and a root deploy entrypoint, none of it known to `mix host.converge` or `mix host.deploy`, which name every per-instance path from the one release (`workstation_script/3` at `packages/lagrange_host/lib/lagrange_host.ex:160`). A converge that rewrites the Caddyfile drops it, its runtime route reconciler is off because it would replace production's routes, and every deploy is a hand-run script. This change makes a second instance of a product a standard row the same tooling serves, and adopts the hand-installed one with its data.

## What Changes

- **An instance is a tenant row that names its release (`deployment/FR-2042`).** A `lagrange_tenants` row MAY set `release: R`; it is then an instance of the product whose release is R. `mix host.converge`, `mix host.deploy`, `mix host.rollback` and `mix host.status` take `--instance NAME` and act on that row with everything named for the row (accounts, `/opt/NAME`, `/etc/NAME/NAME.env`, `/var/lib/NAME`, the units, the database and its roles, the slice, the site file, the live-commit ref) while building and running release R. `--instance` names only an instance row, never the production row. Without it every command is byte for byte today's.
- **An instance's runtime routes are its own (`deployment/FR-2043`).** The release reads `LAGRANGE_INSTANCE` from its env; the Caddy route reconciler writes under that prefix, so the staging reconciler runs and never replaces a production route, and the edge accepts a row whose `release` names the product.
- **Adopting a hand-installed instance keeps its data (`deployment/FR-2044`).** The standard paths keep an existing `/etc/NAME/NAME.env` and its secrets; an instance converge that finds that env file and no database of the derived name refuses before any database step, naming the database it expected, so a converge never puts an empty database behind kept secrets. Axonn adopts `axonnstage` by renaming its database and retiring the hand-installed unit, site, entrypoint and sudoers file (task 4.1).

## Non-Goals

- Tenant apps under the staging domain (`*.stage.axonn.io` on demand): that needs the per-row ask listener of `serve-a-products-staging-beside-its-production` (`deployment/FR-335`). The staging row serves its declared names, as the hand install does.
- Promotion, environment labels, mail and payment guards, slice weights, reserved labels and host-only cookies: they stay in `serve-a-products-staging-beside-its-production` (`deployment/FR-336` to `FR-341`, `routing/FR-062`).
- A staging machine of its own. A row moves between host inventories as data, as it does today.
- Sandboxes for staging (gateway socket, tenant cluster, snapshot root). The instance runs without gateway access, as the hand install does.
- When the loop deploys staging: `stage-each-landing`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-2042` to `deployment/FR-2044`.

## Impact

- `packages/lagrange_host`: `LagrangeHost` (an instance resolved from the inventory's rows), `LagrangeHost.Allocation` (the `release` key), `LagrangeHost.Edge.namespace/4`, `LagrangeHost.Trunk.ref/1`, the tasks `host.converge`, `host.deploy`, `host.rollback`, `host.status`, the platform role's release env and its databases preflight.
- `packages/lagrange_hosting`: `Lagrange.Hosting.Routing.CaddyClient.prefix/0`.
- Axonn: an `axonnstage` row in `ops/ansible/inventory/group_vars/all/products.yml`, `{{ lagrange_product }}` in place of the literal `axonn` in its product vars, and the one-time adoption on the production host.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/staging.ex`: the loop's staging deploy passes `--instance` (`stage-each-landing`).
- Axonn: `ops/staging-temp/axonnstage-deploy` and the hand-installed `axonnstage` artefacts (Axonn `afe2e9ef7`) run staging today; the `axonnstage` row replaces them.
- Reelsberry and RESHER: a staging row beside production on their host, with the same commands.

Cost: one optional row key, one `--instance` switch on four tasks, one release env variable, one converge refusal.
Escape hatch: a product sets no `release:` on any row and runs `mix host.*` without `--instance`; everything converges and deploys as before.
