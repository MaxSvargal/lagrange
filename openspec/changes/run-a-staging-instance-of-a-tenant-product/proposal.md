## Why

Reelsberry needs a staging instance, `reelsberrystage` at `https://stage.reelsberry.com`, on the shared host axonn-prod beside its production. `run-a-staging-instance-of-a-product` (`deployment/FR-2213`) makes an instance a `lagrange_tenants` row with `release:` and resolves `--instance` from the product's own `lagrange_tenants` (`instance!/3` at `packages/lagrange_host/lib/lagrange_host.ex:168`). A tenant product names its host with `lagrange_host` or `lagrange_host_owner` and declares no rows: the host repo (Axonn) owns them. So `mix host.converge --instance reelsberrystage` in Reelsberry is refused, and even past that refusal the tenant play would serve the instance on Reelsberry's own `lagrange_products` entry, which holds production's epmd port (Reelsberry `ops/ansible/inventory/group_vars/all/products.yml`).

Reading that path also showed that a host repo's instance (`axonnstage`) took the default slot table and epmd port 4369, which are production's, because the platform defaults looked the instance up in `lagrange_host_products`, where it is not listed (`packages/lagrange_host/priv/ansible/roles/platform/defaults/main.yml:2`).

## What Changes

- **A tenant runs an instance on its host's row (`deployment/FR-2233`).** A tenant lists its instance names in `lagrange_instances`; `--instance NAME` accepts a name from that list. The converge names NAME as the only product of the run and passes the release, and the tenant play takes NAME's slots, ports, routes and domains from NAME's row in the host ledger, as it does for production. A ledger without NAME's row, or with a row of another release, stops the converge before any change.
- **An instance serves on its own row's ports (`deployment/FR-2234`).** The platform defaults take an instance's slot table and epmd port from its allocated row; the release env's `PORT`, `ADMIN_PORT` and `LAGRANGE_PLATFORM_UPSTREAM` follow the slot table the converge serves on.

## Non-Goals

- Writing the host's row from the tenant. The row stays the host repo's: Axonn adds `reelsberrystage` (index 3, `release: reelsberry`) to its `lagrange_tenants` and converges the host first.
- Instances of instances, and an instance with another tenant's release.
- Everything `run-a-staging-instance-of-a-product` leaves out (tenant apps under the staging domain, promotion, sandboxes).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-2233` and `deployment/FR-2234`.

## Impact

- `packages/lagrange_host`: `LagrangeHost` (instances of a tenant), the task `host.converge` (the tenant instance's extra vars), the `platform` role's ledger checks and defaults, the `host_context` role's defaults, the release env fragment `kernel.env.j2`.
- Reelsberry: `lagrange_instances: [reelsberrystage]` and `{{ lagrange_product }}` in place of its per-instance literals.
- Axonn: the `reelsberrystage` row in `lagrange_tenants`.

## Consumers

- Reelsberry `ops/ansible/inventory/group_vars/all/*.yml`: declares the instance.
- Axonn `ops/ansible/inventory/group_vars/all/products.yml`: holds the row the ledger carries.

Cost: one inventory key in each tenant that runs an instance, and one row in its host repo.
Escape hatch: a tenant without `lagrange_instances` converges and deploys exactly as before.
