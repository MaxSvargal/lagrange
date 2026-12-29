# SCR-001: a lane-class step waits behind whole checks because every `step:NAME` counts as a heavy gate

Status: accepted

Recommended: accept the replacement: a `step:NAME` claim of class lane runs as `precommit-step:NAME`.

## Trigger

Signature: contradiction
Criterion: `deployment/FR-527/S1`
Iterations affected: 0 (found on the check host, 2026-12-28)
Cost to date on this criterion: $0.00

## Current text

> **`deployment/FR-527`**: a heavy gate (`prepush`, `step:NAME`) SHALL take a lane-gate seat only while fewer than `LANE_GATE_SEATS` minus one seats are held by heavy gates
>
> **`testing/FR-1476`**: The rerun of a heavy gate's step SHALL stay `step:NAME` (`deployment/FR-422`).
>
> **`deployment/FR-560`**: For a `prepush` or `step:NAME` claim attached to its client that passes `--wait`

## Why the loop cannot satisfy it

A lane asks for one named step, such as `step:credo` on its changed files.
The texts put it in the heavy queue behind full checks: one such claim held
a lane-gate seat for three hours while it waited. The same step sent as
`precommit-step:credo` runs at once in a precommit slot.

## Fault layer

Spec

The three texts name `step:NAME` as heavy without its class. The class came
later.

## Proposed replacement

> A `step:NAME` claim of class `lane` SHALL run as `precommit-step:NAME`: in
> a precommit slot, outside `mix gatehouse.heavy`, never on the host's
> prepush seat. `step:gatehouse.lanes` and a `step:NAME` claim of class
> `main` or `land` SHALL stay heavy gates.

`deployment/FR-527`, `deployment/FR-560` and `testing/FR-1476` read
"`step:NAME`" as such a heavy step.

## Behavior change?

**YES**

A lane's step starts in a precommit slot. A busy host answers such a claim
with exit 75, as it answers a precommit, also with `--wait`. An overload
rerun of a prepush's step that names no class has class lane, so it runs as
a light step.

## Blast radius

coupled
Capabilities affected: deployment, testing

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/deployment/spec.md
- [ ] specs/testing/spec.md (`testing/FR-1476/S2`)
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `testing/FR-1476/S1`, `testing/FR-1476/S2`, `deployment/FR-560/S1`

## Alternatives considered

- A second queue for light steps. Rejected: the precommit slots are that
  already.
- Raise the count of heavy runs on the check host. Rejected by the owner.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: A lane step is a light run; one held a seat for three hours in the heavy queue.
