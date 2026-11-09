# SCR-001: an approved change whose id is taken has no lawful way to move

Status: accepted

## Trigger

Signature: contradiction
Criterion: `verification/FR-1031/S2`
Iterations affected: 0 (raised while specifying `renumber-approved-ids-through-a-proposed-contract`)
Cost to date on this criterion: $0.00

## Current text

> - **GIVEN** the collision of S1 where the lane's change has `status: approved`
> - **WHEN** the trial merge runs
> - **THEN** it fails, naming the id and both changes, and renumbers nothing

## Why the loop cannot satisfy it

`Gatehouse.OpenSpec.Ids.collisions/1` gives a contested id to the change
with the earliest `created:`, so the approved change can be the one that
must move. S2 fails the trial merge and offers no next step; the lane
cannot edit an approved `contract.yaml`, and no approval path accepts a
pure id rename. Lanes worked around it by editing `contract.yaml`
directly, which is the bypass the read-only rule exists to stop. S2 and
"an approved `contract.yaml` is read-only" cannot both hold while the
collision rule picks the approved change.

## Fault layer

Spec

S2 states the observable result of a collision on approved work; the
contradiction is in that result, not in code or tasks.

## Proposed replacement

> - **GIVEN** the collision of S1 where the lane's change has `status: approved`
> - **WHEN** the trial merge runs
> - **THEN** it renumbers by `verification/FR-1111`: the change, its tests and `proposed/contract.yaml` name the next free id, `contract.yaml` is unchanged, and the person queue holds one ids-only approve item

## Behavior change?

**YES**

Today the trial merge fails; under the replacement it succeeds and
queues an approval. A person decides.

## Blast radius

coupled
Capabilities affected: verification

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/verification/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `verification/FR-1031/S2`

## Alternatives considered

- Make the draft side always renumber, whatever `created:` says. It
  keeps S2 as written, but two approved changes can still collide, and
  the earliest-created rule exists so a long-lived change keeps its
  ids. Rejected.
- Keep S2 and add a person-only manual procedure. It leaves the hand
  edit as the fast path. Rejected.

## Decision

By: owner
Date: 2026-11-09
Rationale: accepted as proposed; `hand-back-a-lane-after-a-trial-merge`
archives with S2 as written (today's behaviour, which its tests
assert), and `renumber-approved-ids-through-a-proposed-contract`
carries the replacement as a MODIFIED `verification/FR-1031` with the
new S2, landing with `verification/FR-1111`.
