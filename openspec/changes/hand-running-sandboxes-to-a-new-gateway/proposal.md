## Why

A deploy builds the sandbox gateway and never switches it. `release.sh build` calls `build_gateway` (`release.sh:244`, `:267`), and `deployment/FR-091` keeps the switch a separate operator step. Axonn runs that step as `ops/host/deploy.sh --gateway` (Axonn `13b01a9ef`, `deploy.sh:179`).

Two outcomes of that step go unnoticed. A gateway that fails its probe is stopped and disabled, the outcome is written as `degraded`, and the step exits 0 (`deploy.sh:202` to `:208`). `deploy-lock.sh:34` copies `degraded` into `deploys.log`, and no alert reads that log. The host's `sandbox-launch` alert (`product-alert:360`) fires only while no release launches a sandbox, so it stays quiet once the platform launches sandboxes itself.

The other outcome is a switch to a gateway that was not running. The step then prints that the platform's sandboxes move to it at the platform's next deploy (`deploy.sh:211` to `:213`), and Lagrange's release reads the gateway socket only when its supervision tree starts (`extension.ex:149`). Running sandboxes stay on the platform's own launcher until someone deploys again.

Both gaps came out of the incidents of 2026-11-04 and 11-05.

## What Changes

- **A degraded deploy raises an operator alert.** The host's minute check reads the last row of `deploys.log`. A `degraded` row fires `deploy.degraded` naming the sha, the time and the unit to read. A later row that is not `degraded` resolves it. This covers the cutover's probe and the gateway step alike.
- **The gateway step adopts running sandboxes.** After a switch to a gateway that passed its probe, the serving release starts its gateway client and moves each sandbox the platform launched itself to the gateway. The step reports how many of how many moved, with no platform deploy. A sandbox that does not move leaves the outcome `degraded`, which the first bullet turns into an alert.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: what a degraded deploy raises, and what a gateway switch does with running sandboxes.

## Impact

- `lagrange_host`: the alerting role's `product-alert` (one check over `deploys.log`), and `priv/bin/gateway.sh` (one `gateway_adopt` function the gateway step calls).
- `lagrange_hosting`: `Lagrange.Hosting.Extension` gains a release command that starts the gateway client at runtime and moves the platform's sandboxes, reusing `BootRecovery` and `ColdStartWorker`'s owed starts.
- Axonn's `ops/host/deploy.sh --gateway` calls `gateway_adopt` where it now prints the next-deploy line.

## Non-Goals

- When the gateway switches, and how a sandbox crosses the socket. `keep-the-gateway-and-product-compatible` (on `lane/gateway-wire`) owns the wire version, the cutover check and the order of gateway and product. This change runs after its `gateway_compatible` check and changes neither.
- Switching the gateway inside a product deploy. `deployment/FR-091` and that change's design D3 keep the lifecycles apart.
- Lifting `--gateway` into the platform's deploy script. `keep-one-copy-of-the-tooling` gives `host.deploy` that hook, and `gateway_adopt` moves with it.
- Zero-downtime moves. A moved sandbox restarts under the gateway, as a gateway restart already relaunches every sandbox.

## Assumptions

- "Adopt" means relaunch under the new gateway. A process the platform started cannot change its parent, so the release stops each one and starts it again through the gateway.
- `deploys.log` is readable by the alert user, as the deploy marker already is.
- One alert per host covers both degraded sources, because the operator's next step is the same. They read the unit the alert names.

## Consumers

- Axonn's `--gateway` step gains one call, and its host gains the alert at the next converge.
- Reelsberry takes both through its Lagrange pin when it joins the shared host.

Cost: one alert check, one shell function, one release command.
Escape hatch: a host with the gateway unit stopped adopts nothing, and the alert resolves at the next good deploy.
