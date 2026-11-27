## Why

On 2026-11-12 the Axonn staging host locked ex_sandbox 1.12.2 in a release and never ran it. The before_cutover step `gateway-upgrade.sh` switched the gateway only when the release shared no wire version with it, and 1.12.2 spoke the same wire as the running gateway, so the step restarted nothing. `mix host.status` reported the gateway `ok`, since it read only the unit's state. A manual `gateway-switch.sh` then lost all 15 running sandboxes at once, and boot recovery queued every repair together. An earlier switch with about 30 simultaneous boots had driven the load to about 190 and broken launches.

ex_sandbox v1.12.3 (0d155f54) stops a failed boot's scope, and the packages still declare v1.12.2, so Axonn overrides the pin.

## What Changes

- **The packages take ex_sandbox v1.12.3.** `lagrange_hosting`, `lagrange_browser` and `lagrange_model_access` declare the tag; `mix.lock` moves to 0d155f54.
- **A cutover runs the gateway its release locks** (`deployment/FR-342`). The after_build step records the gateway release a product release locks in its `GATEWAY_ID`. While the gateway unit runs, the before_cutover step switches it whenever it runs another release, not only on a wire mismatch, and still stops the cutover when the unit is not active after the switch. A locked gateway that was not built leaves a running gateway that speaks the release's wire; a rollback runs the gateway its own release locks.
- **The status names the running and the locked gateway** (`deployment/FR-343`). The `gateway` item of `lagrange-status`, which `mix host.status` and `mix host.probe` read, names the gateway release the unit runs and fails when the serving release locks another, naming `mix host.gateway`.
- **Lost sandboxes come back in batches** (`deployment/FR-344`). Boot recovery, which every gateway `hello` runs, marks every lost sandbox `starting` at once and queues the owed starts three at a time, each batch after the last has left `starting` or a timeout has passed. `config :lagrange_hosting, Lagrange.Hosting.BootRecovery, batch: N, batch_timeout_ms: M` sets both.
- **A product's override follows the upstream's pins or says why** (`testing/FR-1194`). A new `upstream_pins` gate step in the `:product` preset fails when a product overrides a dependency to another tag, ref, branch or version than the upstream's `packages/*/mix.exs` declare, unless a comment next to the override names the reason, and reports an override that now matches as removable.
- **The version decision is Elixir.** `priv/bin/gateway-plan.exs` reads the locked release, the wire versions and the running link, and says keep, switch or refuse. The shell steps keep only `systemctl`, the link flip and the deploy lock.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: when a cutover switches the gateway, what the status says of its release, and how lost sandboxes come back.
- `testing`: the `upstream_pins` gate step.

## Impact

- `lagrange_hosting`: `priv/bin/gateway-plan.exs` (new), `gateway.sh`, `gateway-build.sh`, `gateway-upgrade.sh`, `gateway-switch.sh`; `Lagrange.Hosting.BootRecovery`; `roles.exs` sets `lagrange_gateway_root`; `mix.exs`.
- `lagrange_host`: `roles/platform/files/lagrange-status` and the `lagrange_gateway_root` default. No package name enters `lib` or `priv/bin`.
- `lagrange_browser`, `lagrange_model_access`: `mix.exs`. `mix.lock`.
- `gatehouse`: `Gatehouse.UpstreamPins` (new), the `:upstream_pins` step and the `:product` preset.
- Products: a product that builds its gate list by hand adds `Gatehouse.Steps.step(:upstream_pins)`. Axonn can drop its ex_sandbox override once it takes this pin.

## Non-Goals

- Running the switch through an Ansible role. See design.md, D1.
- A drift-role check of the gateway release. See design.md, D2.
- Relaunching sandboxes from the host script. Only the platform knows which sandboxes are owed and where; see design.md, D3.
