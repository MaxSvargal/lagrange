## Why

An operator learned of three kinds of host trouble only by reading logs. A sandbox recorded `failed`, or left `starting` after its start died with a node, raised no alert: `sandbox/FR-304` made a boot that cannot serve fail loudly in the record, and nothing told the operators the record moved. `mix host.status` and `mix host.probe` said nothing of the sandbox gateway, and a host without `/usr/local/bin/lagrange-status` read as "the status command exited 1". The descriptor alert of `deployment/FR-213` watched the gateway only, so a release slot could run out of descriptors unannounced.

## What Changes

- Each minute's application check counts the `failed` sandboxes and those `starting` for longer than the start's hold, and keeps one operator alert, `sandboxes.stranded: N failed, M starting for over S s`, firing while either is above zero. A change in the counts fires a new alert; zero resolves it (`sandbox/FR-305`).
- `lagrange-status` prints a `gateway` item, the state of the unit `lagrange_gateway_unit` names, which hosting sets to `ex-sandbox-gateway.service`. `mix host.probe` reads the same item. Both tasks name a missing `lagrange-status` and send the operator to `mix host.converge` (`deployment/FR-219`).
- The descriptor reader counts the product's release slots beside the units an extension names, so the probe fails and the host alert warns and escalates on a slot's headroom as on the gateway's (`deployment/FR-220`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: adds `sandbox/FR-305`.
- `deployment`: adds `deployment/FR-219` and `deployment/FR-220`.

## Non-Goals

- No second boot deadline. The stuck count reads the hold `sandbox/FR-304` already applies.
- No repair. The alert counts; the repair passes and the owner's restart move the records.
- No gateway health beyond its unit's state. The gateway heartbeat of `sandbox/FR-281` covers remote gateways.

## Impact

`packages/lagrange_hosting`: `stranded_sandboxes.ex` (new), `workers/check_applications.ex`, `application_liveness.ex` (`hold_ms/0`) and `priv/ansible/roles/roles.exs`. `packages/lagrange_host`: the `platform` role's `lagrange-status`, `product-descriptors` and defaults, `LagrangeHost.Report` and `mix host.probe`.

## Consumers

- Axonn and Reelsberry get the alert at their next release, and the status and descriptor items at their next converge.

Cost: two counts a minute, one systemctl read per status call.
Escape hatch: an operator who wants no gateway item sets `lagrange_gateway_unit: ""`.
