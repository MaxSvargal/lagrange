## Why

`lagrange_host` is the host toolkit every product uses, yet it knows one package's internals: the ex_sandbox gateway that `lagrange_hosting` brings. `release.sh` builds and smoke-tests the gateway release, `gateway.sh` and `gateway-switch.sh` switch it, `release.sh` refuses a cutover the running gateway cannot serve, `mix host.gateway` and `host_command(:gateway)` run the switch, and `LagrangeHost.Logs` names `ex-sandbox-gateway.service`. A product without sandboxes still carries all of it, and the next package with a host-side process would have to edit `lagrange_host` the same way.

`deploy-every-product-with-the-framework-scripts` adds the extension point (`deployment/FR-273`, deploy steps declared in a roles manifest). This change moves the gateway onto it, so `lagrange_host` names no package.

## What Changes

- **Deploy steps gain an `after_build` phase** (`deployment/FR-274`): run as the build account in the checkout, after the product release is built, with the release directory. A failing step stops the deploy before the cutover.
- **Host commands are declared, not hard-coded** (`deployment/FR-275`): a roles manifest names `deploy: [commands: %{"gateway" => "priv/bin/gateway-switch.sh"}]`; `mix host.run NAME` runs it on the host as root under the product's environment. `mix host.gateway` stays as the name for `mix host.run gateway`.
- **lagrange_host names no package** (`deployment/FR-276`): the units a deploy's log window reads come from the manifests' `lagrange_descriptor_units`, and a package test fails when `lagrange_host`'s `lib` or `priv/bin` names `ex_sandbox` or the gateway.
- **The gateway moves to lagrange_hosting:** `gateway.sh`, `gateway-switch.sh`, the gateway build, smoke and wire record (an `after_build` step), and the cutover's wire refusal (the `before_cutover` step `deploy-every-product-with-the-framework-scripts` adds). Their tests move with them. Behaviour is unchanged: `deployment/FR-091`, `FR-219`, `FR-222`, `FR-233`, `FR-266` and `FR-268` keep their scenarios.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: an `after_build` deploy-step phase; declared host commands; lagrange_host names no package.

## Impact

- `lagrange_host`: `priv/bin/release.sh` loses `build_gateway`, `smoke_gateway`, `record_wire` and `gateway_serves`; `gateway.sh` and `gateway-switch.sh` leave; `deploy.sh` runs `after_build` steps; `LagrangeHost.host_command/2`, `LagrangeHost.Logs.units/1`, `LagrangeHost.Playbook` (reads `deploy: [commands: …]`), `mix host.gateway` becomes an alias of a new `mix host.run`.
- `lagrange_hosting`: `priv/bin/gateway.sh`, `gateway-switch.sh`, `gateway-build.sh`, `gateway-upgrade.sh`; its `roles.exs` declares the steps and the `gateway` command; tests move from `lagrange_host/test`.
- Products: none. `mix host.gateway` keeps working; a product's own `ops/host/deploy.sh` still wins (`deployment/FR-098`).

## Non-Goals

- Changing what the gateway switch, build or wire check do.
- Moving `lagrange-status`'s gateway item: it already reads the unit from `lagrange_gateway_unit`, which hosting's manifest sets.

## Consumers

- `packages/lagrange_host/priv/bin/release.sh` builds the gateway today; Axonn and Reelsberry deploy through it.
- Reelsberry deploys the same scripts and gains nothing new; a product without lagrange_hosting stops carrying gateway code paths.

Cost: one more step phase and a `commands:` key read from the manifests, one `mix host.run` task, and a moved set of scripts.
Escape hatch: a product's own `ops/host/deploy.sh` still replaces the framework's deploy, and a manifest that declares no step runs none.
