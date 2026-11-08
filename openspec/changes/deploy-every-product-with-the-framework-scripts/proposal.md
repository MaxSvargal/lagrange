## Why

The 2026-11-08 staging deploy of Axonn's placement fix took four attempts, and each failure came from the host path rather than the code. Axonn deploys through its own `ops/host/deploy.sh`, while `mix host.gateway` runs Lagrange's `gateway-switch.sh`. The two disagree: the framework script printed a switch to 1.12.1 and left the gateway on 1.10.0, because `mv -f current.new current` moves the new link into the directory `current` points to. Then the switch and capability scripts were not executable (exit 126). Then the converge guard stopped on Reelsberry, a declared guest. Then the cutover's health check failed with `eaddrinuse` while the release was serving. Finally, new sandboxes could not reach their databases because 21 warm pools filled the tenants cluster's 100 connections.

A product should deploy through the framework's tasks with no host scripts of its own. Every gap above should be checked before anything moves.

## What Changes

- **The gateway switch moves `current` and checks it.** The link is replaced in place, and the switch fails if `current` does not resolve to the locked release afterwards.
- **The framework's scripts deploy a product that ships none.** Lagrange's `deploy.sh` does what Axonn's does today:
  - before the build, it converges the host roles the release reads;
  - it refuses a cutover whose host inputs (the browser install) were not installed from the commit being deployed;
  - `mix host.graders` gets a framework runner.
- **A deploy upgrades the gateway when the new release needs it.** The wire check runs before the build. A deploy whose release needs a newer gateway switches the gateway in the same run, instead of failing at the cutover and leaving the operator to run `mix host.gateway`.
- **Every script a host task runs is executable in the package,** and a package test fails if one is not.
- **A declared guest passes the foreign-product guard,** covered by a test.
- **The converge refuses a tenant connection budget the sandboxes can overrun.** The most sandboxes the host admits, times the server connections each one's pool holds, plus the reserved connections, must fit `max_connections`.
- **The cutover health check reaches the serving release without colliding with its distribution port.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: the gateway switch takes effect or fails; a product needs no host script of its own; a deploy upgrades a gateway its release needs; host scripts are executable; a declared guest converges; the tenant connection budget covers the sandbox ceiling; the health check does not collide with the serving node.

## Impact

- `lagrange_host`:
  - `priv/bin/gateway-switch.sh`, `deploy.sh`, `host-health.sh`;
  - a new `graders.sh`;
  - `LagrangeHost.host_command/2,3`;
  - `mix host.graders` and `mix host.deploy`;
  - `priv/ansible/roles/databases/tasks/preflight.yml` and `roles/sandbox_databases` (pgbouncer pool per sandbox database);
  - tests under `packages/lagrange_host/test`.
- Products: Axonn deletes `ops/host/deploy.sh`, `probe.sh`, `graders.sh` and `lagrange-pin.sh` once it pins the release that carries this (Axonn change `deploy-axonn-with-the-framework-scripts`). Reelsberry ships none today and keeps working.
- Inventory: a new `lagrange_pgb_sandbox_pool_size`, and the preflight reads the gateway's sandbox ceiling.

## Non-Goals

- Moving the deploy off shell scripts into Elixir.
- Changing what a rollback does. It stays a release switch with no down migration.
- Alerting on drift or pool saturation.

## Assumptions

- A product that ships `ops/host/deploy.sh` still wins over the framework's script (`deployment/FR-098`). This change makes the product script unnecessary; it does not remove the override.
- Five server connections per sandbox database, as measured on staging, is the sandbox app's pool held warm through pgbouncer in transaction mode.

## Consumers

- Axonn deploys through `ops/host/deploy.sh` today. It moves to `mix host.deploy`, `mix host.gateway` and `mix host.graders` running the framework's scripts.
- Reelsberry already deploys through the framework's `deploy.sh` and gains the gateway upgrade, the input check and the budget check.

Cost: one fixed `mv`, two steps moved from Axonn's script into the framework's, a graders runner, one preflight assertion, one package test.
Escape hatch: a product that ships `ops/host/deploy.sh` or `ops/host/graders.sh` still runs its own.
