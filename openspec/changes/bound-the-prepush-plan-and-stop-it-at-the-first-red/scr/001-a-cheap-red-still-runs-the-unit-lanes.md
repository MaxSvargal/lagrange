# SCR-001: a red cheap step still lets a keep-going prepush run its heavy work

Status: accepted

Recommended: accept; port SCR-003 of `slim-the-docker-tier`, which the owner accepted on 2026-11-16, to `testing/FR-1123`, which moved into this change the same day.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `testing/FR-1123`
Iterations affected: 0 (the accepted text landed in `slim-the-docker-tier`, which no longer holds the requirement)
Cost to date on this criterion: $0.00

## Current text

> `GATEHOUSE_KEEP_GOING=1` SHALL keep every lane and turn as
> `testing/FR-1073` does.

## Why the loop cannot satisfy it

The diagnosis is SCR-003 of `slim-the-docker-tier`
(`openspec/changes/slim-the-docker-tier/scr/003-a-cheap-red-still-runs-the-unit-lanes.md`):
`testing/FR-1308` of `stop-a-prepush-at-its-first-cheap-red` starts no
further step or lane after a red of the prepush cheap stage whatever
`GATEHOUSE_KEEP_GOING` says, and its `testing/FR-1308/S3` contradicts the
sentence above for that one case. The owner accepted that SCR on
2026-11-16 (commit 2b48f2c8a). The same day de9d925fd moved
`testing/FR-1123` and its task into this change, so the accepted edit was
applied to a change that no longer holds the requirement, and this change
still carries the old sentence.

## Fault layer

Spec

## Proposed replacement

> `GATEHOUSE_KEEP_GOING=1` SHALL keep every lane and turn as
> `testing/FR-1073` does, except after a red of the prepush cheap stage,
> where `testing/FR-1308` applies.

New scenario `testing/FR-1123/S4` (keep going after a cheap red), as
SCR-003 words it.

## Behavior change?

**YES**

As SCR-003 of `slim-the-docker-tier` states: with `GATEHOUSE_KEEP_GOING=1`
a prepush whose cheap step fails no longer runs its heavy-tier lanes and
turns.

## Blast radius

coupled
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml (one scenario added under `testing/FR-1123`)
- [x] specs/testing/spec.md (`testing/FR-1123` last sentence and S4)
- [x] tasks.md (task 2.3)
- [x] design.md (D5) and proposal.md
- [ ] tests for `testing/FR-1123/S3` and `S4`

## Alternatives considered

- Leave the accepted text in `slim-the-docker-tier` only. Rejected: that
  change no longer holds `testing/FR-1123`, so two texts would disagree
  and a grader of `testing/FR-1123/S3` would fail the built behaviour.

## Decision

By: person (owner)
Date: 2026-11-16
Rationale: accepted as SCR-003 of `slim-the-docker-tier` (commit 2b48f2c8a); this SCR carries that decision to the change that holds `testing/FR-1123` since de9d925fd.
