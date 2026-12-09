## Why

`Lagrange.Hosting.Beam.Admission.register/1` creates a gateway row, runs its conformance and, when no group failed, marks it available and opens its link (`packages/lagrange_hosting/lib/lagrange/hosting/beam/admission.ex:59`). The workspace probe (`sandbox/FR-345`) runs later, asynchronously, when the link says hello (`packages/lagrange_hosting/lib/lagrange/hosting/beam/links.ex:100`). So the operator who registers a gateway is told it is available, and a minute later the probe fails and the row goes unavailable with `probe_failed`, seen only in the log (`## Evidence`). Placement may also have sent a sandbox to it in between. A gateway whose converged storage does not match the platform release fails the probe in exactly this way.

## Evidence

- 2026-12-07..09, registering a new gateway: `Admission.register/1` returned `{:ok, %Gateway{available: true}}`; the link's hello then ran `WorkspaceProbe.run/2`, which failed with `{:provision, {:error, :enoent}}`, and `Links` marked the row unavailable with reason `probe_failed`. The platform release's workspace storage and the gateway's converged storage did not match.
- `packages/lagrange_hosting/lib/lagrange/hosting/beam/admission.ex:59` on c0e1f7a194: `pass/1` marks the gateway available, then calls `Links.open/1`.
- `packages/lagrange_hosting/lib/lagrange/hosting/beam/links.ex:100` on c0e1f7a194: `hello/2` runs the probe and refuses the gateway on failure.

## What Changes

- **`sandbox/FR-1591`: admission returns the workspace probe's verdict.** `register/1` and `admit/1` open the gateway's link, await its hello and the workspace probe, and mark the gateway available only when the probe passes; otherwise they return `{:error, {:workspace_probe_failed, step, reason}}` (a probe that does not finish within its timeout is the step `:timeout`) and the row is unavailable with reason `probe_failed`. Placement never sees the gateway before its probe passed.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: `sandbox/FR-1591` (added), beside `sandbox/FR-280` (admission on conformance) and `sandbox/FR-345` (the workspace probe).

## Non-Goals

- Changing the probe's steps or the conformance groups.
- Re-probing an admitted gateway on a schedule.
- Migrating workspaces between storage modes; base `b6ce661c28` (2026-12-08) dropped the NFS path, so a mode comparison at admission has nothing left to compare.

## Metric

- Gateways reported available and then taken out by the probe: 1 in 2026-12-07..09; target 0.

## Impact

- `packages/lagrange_hosting`: `Admission` (`pass/1` awaits the link and probe), `Links` (a synchronous probe call for admission), `test/lagrange/hosting/beam/gateway_admission_test.exs`.
- Products (Axonn) calling `register/1`: the call takes up to the probe's timeout (60 s) longer and returns the real verdict.


## Consumers

- Axonn, whose sandboxes are placed on admitted gateways (`apps/axonn/test/axonn/hosting/beam/gateway_loss_test.exs`): a gateway whose workspace probe fails is never chosen, and its operator's registration returns the refusal instead of a false `{:ok, ...}`.
  - Cost: registration waits for the probe.
  - Escape hatch: none needed; the refusal names the fix.

Generic: Reelsberry, a peer product on the same hosting, gets the same verdict from `Lagrange.Hosting.Beam.Admission` when it registers a gateway.
