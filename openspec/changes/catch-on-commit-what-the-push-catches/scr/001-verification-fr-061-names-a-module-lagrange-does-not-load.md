# SCR-001: `verification/FR-061/S1` names `PhoenixTest.Playwright`, which names nothing in the tree, and `openspec.check` is red on `main` until this change is archived

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

Recommended: archive this change next, which removes `verification/FR-061` as its delta already says; until then accept one row for `PhoenixTest.Playwright` in `ops/baselines/spec_refs.baseline` and drop it in the archive commit.

## Trigger

Signature: contradiction
Criterion: `verification/FR-061/S1`
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> - **THEN** each defines its flows with `journey`, and none imports `PhoenixTest.Playwright` or defines a function

## Why the loop cannot satisfy it

`Gatehouse.OpenSpec.SpecRefs` reports "`PhoenixTest.Playwright` names
nothing in the tree" at `openspec/specs/verification/spec.md:1038` on the
base. The spec is read-only for agents, so the line cannot be edited. This
change already removes `verification/FR-061` (see its REMOVED delta), but
a removal only takes effect when the change is archived, so the check stays
red on every branch until then.

## Fault layer

Spec

The requirement grades a product that left this repository. The fault is
in the spec text, not in the code or in a task.

## Proposed replacement

> The removal of `verification/FR-061` in this change's delta, applied by
> archiving the change. No new text.

## Behavior change?

**NO**

No behavior of the platform changes: nothing in Lagrange can satisfy
`verification/FR-061` today, and the only effect is that the reference
check stops reporting a scenario no one can run.

## Blast radius

contained
Capabilities affected: verification

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/verification/spec.md (applied by the archive, as the delta says)
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `verification/FR-061/S1` and `S2`, already dropped from `ops/baselines/unlinked_scenarios.baseline` by the archive commit

## Alternatives considered

- Edit the scenario in `openspec/specs/verification/spec.md` to drop the
  module name. Rejected: the spec is read-only for agents and the delta of
  this change already removes the whole requirement.
- Leave the check red until the archive. Rejected: it fails the batch gate
  of every branch in the meantime.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; commit 8b03624316 (2026-11-15) rewrote verification/FR-061/S1 to name the browser driver in prose, so the living spec names no PhoenixTest.Playwright and SpecRefs has nothing to report; no baseline row is needed, and the delta still removes FR-061 at archive (task 4.2).
Superseded-by: commit 8b03624316 (Name the browser driver in prose)
