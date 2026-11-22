
# SCR-001: host-owns-the-machine and host-two-products-on-one-machine edit five requirements with no order

Status: accepted

## Trigger

Signature: contradiction
Criterion: `deployment/FR-094`, `deployment/FR-202`, `deployment/FR-203`, `deployment/FR-206`, `deployment/FR-209`
Iterations affected: 0 (found by the overlap scan drafted as `verification/FR-1137`)
Cost to date on this criterion: $0.00

## Current text

`.openspec.yaml` of this change (newest copy, `lane/edge-impl`) has no
`depends_on:` line.

Overlap scan of 2026-11-06 over every local `lane/*` branch and `main`,
open changes only, each change read from its newest lane copy:

| Id | `host-two-products-on-one-machine` (in-progress, 37/40, `lane/host-harden`) | this change (in-progress, 25/43, `lane/edge-impl`) |
|---|---|---|
| `deployment/FR-094` | MODIFIED | MODIFIED |
| `deployment/FR-202` | ADDED | MODIFIED |
| `deployment/FR-203` | ADDED | MODIFIED |
| `deployment/FR-206` | ADDED | MODIFIED |
| `deployment/FR-209` | ADDED | MODIFIED |

## Why the loop cannot satisfy it

Neither change reaches the other through `depends_on`. Archive replaces
a requirement with the delta's block, so the change archived second
wins. If this change archived first, its MODIFIED blocks for `FR-202`,
`FR-203`, `FR-206` and `FR-209` would name requirements the living spec
does not hold yet, and `host-two-products-on-one-machine` would then add
its owner and guest text over this change's host and tenant text.

## Fault layer

Spec

The order is a property of the change's metadata, which the lane may
not edit.

## Proposed replacement

`.openspec.yaml`, one line added after `level: platform`:

```yaml
depends_on: [host-two-products-on-one-machine]
```

The spec delta is unchanged. Each of this change's five blocks is
already the merged requirement: it was written over
`host-two-products-on-one-machine`'s text and reads it as host and
tenant (proposal, Capabilities: "which this change reads as host and
tenant"). The scenarios it leaves out (`FR-202/S5`, `S6`, `S8`, `S9`,
`FR-206/S9`, `S10`) grade the owner and guest variables this change
removes as **BREAKING**.

## Behavior change?

**NO**

The change already modifies requirements that only
`host-two-products-on-one-machine` adds, so it cannot archive first;
the line records an order the delta already implies. No requirement
text, scenario, task or test changes.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] `.openspec.yaml` (`depends_on:`)
- [ ] none of contract.yaml, specs/, tasks.md or tests

## Alternatives considered

- Make `host-two-products-on-one-machine` land second. Rejected: it adds
  the requirements this change modifies, it is at 37 of 40 tasks, and
  its owner and guest text would replace the host and tenant text.
- Leave the order to whoever archives. Rejected: archive order is not
  recorded anywhere a gate reads, and the overlap check flags the pair
  on every precommit until it is.

## Decision

By: person (owner), through the orchestrator under standing permissions 1, 12 and 13
Date: 2026-11-22
Rationale: Accepted as proposed. The `depends_on: [host-two-products-on-one-machine]` line was already added by commit 9fa1edf1a on 2026-11-10, and `host-two-products-on-one-machine` archived on 2026-11-17, so nothing else changes; this records the decision.
