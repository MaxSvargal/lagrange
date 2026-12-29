# SCR-003: the derive phase starts no real agent turn

Status: accepted

Recommended: accept; the derive phase keeps the baseline and ceiling drop and rehearses nothing (`coding-loop/FR-1972` of `take-real-agent-turns-off-the-landing-path`).

## Trigger

Signature: owner decision
Criterion: `coding-loop/FR-389`, `coding-loop/FR-390`, the MODIFIED `coding-loop/FR-246` and `coding-loop/FR-351`, task 3.4
Iterations affected: every train since 2026-11-30 (train286-1130 held 3 h on a real turn)
Cost to date on this criterion: Lagrange trains stopped while dev1's account was at its weekly limit

## Current text

`coding-loop/FR-389`: "a host prepush SHALL rehearse in one turn every change the `loop.rehearsal` step would reject". `coding-loop/FR-390`: the step fails a lane only for its own changes.

## Why the loop cannot satisfy it

The owner, 2026-11-30: a check that needs a real LLM runs apart and is off by default; no gate starts one. The `loop.rehearsal` step is deleted, so FR-390 has no subject, and a rehearsal turn in the derive phase waits on an agent account.

## Fault layer

Spec

## Proposed replacement

FR-389 drops its rehearsal sentence and S4; S1 proves the baseline drop travels with the pass and no turn ran. FR-390 is removed. The MODIFIED FR-246 and FR-351 of this change are dropped; `take-real-agent-turns-off-the-landing-path` narrows them. Task 3.4 is dropped.

## Behavior change?

Yes: the derive phase no longer writes rehearsal records.

## Blast radius

`lagrange-prepush` derive(), `ops/lib/loop_rehearsal.ex` (deleted).

## Downstream regeneration required

Contract rows FR-389/S4 and FR-390/S1 to S3 are removed.

## Decision

By: person (owner, standing permission 13)
Date: 2026-11-30
Rationale: accepted as recommended on the owner's order of 2026-11-30; a check that needs a real LLM runs apart and is off by default, so the derive phase starts no rehearsal turn.
