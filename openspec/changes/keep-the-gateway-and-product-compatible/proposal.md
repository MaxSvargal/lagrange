## Why

A struct change in ex_sandbox breaks the deploy that ships it. ex_sandbox 5374bff, pinned at 1bd29983, added `listed: true` to `%ExSandbox.Sandbox{}`, and that struct crosses the gateway socket as it is. A new client's frame names the atom `:listed`, which an old gateway's `binary_to_term(binary, [:safe])` refuses, so the gateway answers `{:error, :bad_frame}`. An old client's struct has no `:listed` key, so a new gateway answers `{:gateway_raised, "key :listed not found..."}`. Neither mixed pair works, and a deploy always makes one. `mix host.deploy` never switches the gateway (`deployment/FR-091`). On the staging host today the operator deployed with the gateway disabled, then switched it.

## What Changes

- **A sandbox crosses the socket as a versioned map**, not as the struct. Keys are strings. The reader ignores a key it does not know and gives a missing key the struct's default. Gateway wire version 3 carries it. The work lands in FoundryStack/ex_sandbox on a branch cut from the `sandbox-gateway` tip; this change states the platform's requirement and moves the pin.
- **A version mismatch fails with a named error.** The client offers only its own version. The gateway speaks its own and the one before. A client the gateway cannot serve gets `{:error, {:gateway_version, ...}}` on every request, naming both sides, at once.
- **A cutover waits for a gateway that speaks the release's version.** The build records the wire version of the release and of the gateway it builds. Activate and rollback compare the release's with the running gateway's and switch nothing on a mismatch, naming the gateway step. The gateway step refuses a gateway that drops the serving release's version. So the order is gateway first, then product, and each step stays safe alone.
- **The platform proves each pin against the one a host may still run.** A `lagrange_hosting` test runs the pinned ex_sandbox's client against the previous ref's gateway, and the previous ref's client against the pinned gateway, on one peer node.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: how a sandbox crosses the gateway socket, and how the platform proves it across versions.
- `deployment`: when a cutover may switch slots while a gateway runs.

## Impact

- FoundryStack/ex_sandbox, branched from `sandbox-gateway` at 1bd29983: `ExSandbox.Gateway.Protocol` (version 3, the client's version), a new `ExSandbox.Gateway.Wire`, `ExSandbox.Gateway.Server` (version 2 normalization), `ExSandbox.Mechanism.Gateway` (the named refusal).
- `lagrange_hosting`, `lagrange_browser`, `lagrange_model_access` `mix.exs`: the ex_sandbox ref.
- `lagrange_host`: `priv/bin/release.sh` (`build`, `build_gateway`, `activate`, `rollback`) and `priv/bin/gateway.sh` (`gateway_wire`, `gateway_compatible`).
- `lagrange_hosting` tests and `ops/baselines/gateway_wire.tsv` (new), the ex_sandbox refs a host may still run.
- `lagrange_host` `priv/bin/gateway-switch.sh`, from `encapsulate-the-sandbox-libraries`: calls `gateway_compatible` before it restarts the gateway.
- `ops/tiers.exs`: the `gateway_wire` tier and its `prepush` lane.

## Non-Goals

- Restarting the gateway inside a product deploy. `deployment/FR-091` keeps their lifecycles apart, and design D3 says why it stays so.
- Lifting the gateway step into the platform. `encapsulate-the-sandbox-libraries` adds `gateway-switch.sh` and `mix host.gateway` and deletes Axonn's `--gateway`; this change adds the check to that script.
- Merging `sandbox-gateway` into ex_sandbox's `main`. `freeze-the-platform-foundations` owns that.
- Replacing the external term format or the `{packet, 4}` framing. Only the sandbox inside a frame changes form.
- The hardening listed under tasks section 4.

## Assumptions

- The ex_sandbox ref a host may still run is the previous pin, d09d6f46 for the oracle and 1bd29983 once this ships. The baseline table names it; nobody reads it from git history.
- A gateway or product release built before this change records no wire version. It is read as speaking versions 2 and 1, which every such release spoke.
- A new field's default is what a peer without the field does. `listed: true` meets it, because an old gateway lists every sandbox.

## Consumers

- Axonn: its `ops/host/deploy.sh --gateway` step and `apps/axonn/lib/axonn/release.ex`'s sandbox probe meet the mismatch today. After `encapsulate-the-sandbox-libraries` it runs the gateway step as `mix host.gateway`, which carries the check.
- Reelsberry: takes the wire form and the cutover check through its Lagrange pin when it joins the shared host.

Cost: one wire module and a protocol version in ex_sandbox, two shell functions and a recorded file per release in `lagrange_host`, one peer-node test and its baseline row.
Escape hatch: a host with the gateway unit stopped compares nothing, and the platform launches sandboxes itself as `deployment/FR-091` already allows.
