# SCR-001: task 8.2 restarts the gateway through a branch another change deletes

Recommended: accept the proposed text: 8.2 runs the gateway step of the Lagrange pin the product deployed, `mix host.gateway` once the pin carries `encapsulate-the-sandbox-libraries` task 4.1 and `ops/host/deploy.sh --gateway` before that; behaviour NO.

Status: decided
Decision: accepted as proposed (orchestrator, standing permission 1, 2026-11-06); see `## Decision`.
Covers: openspec/changes/close-the-gateway-descriptor-gaps/tasks.md#8.2

## Trigger

Signature: contradiction
Criterion: `deployment/FR-091/S2`
Iterations affected: 0 (found in a planning review before task 8.2 ran)
Cost to date on this criterion: $0.00

## Current text

> - [ ] 8.2 Run the product's `ops/host/deploy.sh --gateway` to restart
> the gateway on the new release. Verify that the gateway unit's
> invocation id changed and that its probe sandbox started
> (`deployment/FR-091` S2).

`design.md`, Migration Plan step 4:

> The product's `ops/host/deploy.sh --gateway` then restarts the gateway
> on the new release, as `deployment/FR-091` keeps that a separate step.

## Why the loop cannot satisfy it

`encapsulate-the-sandbox-libraries` (in-progress, on `lane/land-all`
ab300360a, not yet on `main` c30956dd0) lifts the gateway step into
Lagrange. Its task 4.1 adds `packages/lagrange_host/priv/bin/gateway-switch.sh`
and `mix host.gateway`. Its task 5.1 deletes Axonn's
`ops/host/deploy.sh --gateway` and `gateway_pending`; its `design.md:129`
maps the branch to `mix host.gateway`, "delete the branch once the task
is on the pin".

Today nothing has deleted it. Axonn `main` 2e15f0fe8 still has the branch
(`ops/host/deploy.sh:76`, `:180` to `:222`), and Axonn's Lagrange pin
9a169552a (`mix.lock:67`) has no `gateway-switch.sh`. Task 8.2 runs today
as written.

Task 8.2 waits for the soak and for task 8.1's deploy. If Axonn takes
task 5.1 first, the path 8.2 names is gone, and the loop has no text that
says what replaces it. Read as written, 8.2 is then unsatisfiable; read
loosely, an agent picks a replacement the plan never named.

## Fault layer

Plan

Two changes plan the same step, and the later plan names a path the
earlier plan schedules for deletion. The requirement (`deployment/FR-091`,
a separate gateway step with a probe sandbox) holds under both paths.

## Proposed replacement

Task 8.2:

> - [ ] 8.2 Restart the gateway on the new release with the gateway step
> of the Lagrange pin the product deployed: `mix host.gateway` when that
> pin carries `encapsulate-the-sandbox-libraries` task 4.1, and the
> product's `ops/host/deploy.sh --gateway` before that. Verify that the
> gateway unit's invocation id changed and that its probe sandbox started
> (`deployment/FR-091` S2), and record which step ran.

`design.md`, Migration Plan step 4:

> The product's gateway step then restarts the gateway on the new
> release, as `deployment/FR-091` keeps that a separate step: `mix
> host.gateway` once the product's pin carries
> `encapsulate-the-sandbox-libraries` task 4.1, and `ops/host/deploy.sh
> --gateway` before that.

## Behavior change?

**NO**

Both steps take the deploy lock, switch the unit, start a probe sandbox
and write `degraded` when the probe fails. `gateway-switch.sh` is the
Axonn branch lifted into Lagrange. The verification is unchanged.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/
- [x] tasks.md (regenerate, do not hand-patch): task 8.2
- [x] design.md: Migration Plan step 4
- [ ] tests

## Alternatives considered

- Hold `encapsulate-the-sandbox-libraries` task 5.1 until this task is
  checked. Rejected as the only fix: it couples an Axonn migration lane
  to one release's soak, and the text of 8.2 still names a path with a
  known end date.
- Name only `mix host.gateway`. Rejected: 8.2 may run before Axonn's pin
  carries task 4.1, and then the task names a command the host does not
  have.

## Decision

Decided 2026-11-06: accepted as proposed (orchestrator, standing
permission 1: behaviour NO). Applied to tasks.md 8.2 and design.md
Migration Plan step 4.
