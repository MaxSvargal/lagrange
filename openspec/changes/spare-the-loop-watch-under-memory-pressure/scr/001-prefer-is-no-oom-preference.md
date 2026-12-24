# SCR-001: `ManagedOOMPreference=prefer` does not exist, and oomd judged the whole user manager

Status: accepted

Recommended: a) systemd-oomd judges `lagrange-runs.slice` and not the user manager.

## Trigger

Signature: contradiction
Criterion: `deployment/FR-9176`, `deployment/FR-9176/S1`, `deployment/FR-2638/S1`
Iterations affected: every run, seat and landing on the loop host on 2026-12-24
Cost to date on this criterion: 28 units ended in 2 to 3 minutes by one stall.

## Current text

> `lagrange-runs.slice` SHALL carry `ManagedOOMPreference=prefer`, which each lane-gate seat run takes from its slice

## Why the loop cannot satisfy it

systemd 255 knows `none`, `avoid` and `omit`; it ignores `prefer` in a unit file and refuses it on a transient unit
with "Invalid argument". No preference is inherited from a slice.

## Fault layer

Spec

## Proposed replacement

a) "`lagrange-runs.slice` SHALL carry `ManagedOOMMemoryPressure=kill` with a limit of 60 %, and a lane's seat run SHALL
   carry `OOMScoreAdjust=500`." S1 names that setting in place of `prefer`. FR-2638/S1 speaks of a claim of class `lane`.
b) Drop the sentence and leave the setting to `deployment/FR-9391` alone.

## Behavior change?

**YES**

oomd ends a run only when the run slice itself stalls.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] specs/deployment/spec.md of this change

## Alternatives considered

`avoid` on every unit but the runs: the whole manager would still be judged.

## Decision

By: orchestrator, under the owner's standing grant 12 of 2026-11-13 (contained Lagrange SCRs)
Date: 2026-12-24
Rationale: Option a. One stall ended 28 units of the host today; judging the run slice alone ends one run, and the memory ceilings stay as they are.
