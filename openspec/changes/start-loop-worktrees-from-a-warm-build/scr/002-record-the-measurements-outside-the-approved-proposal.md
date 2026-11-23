# SCR-002: tasks 1.1 and 7.1 write measurements into the approved proposal

Recommended: accept `docs/agents/measurements.md` as the record of both measurements; behaviour NO.

Status: proposed
Covers: openspec/changes/start-loop-worktrees-from-a-warm-build/tasks.md

## Trigger

Signature: contradiction
Criterion: tasks 1.1 and 7.1
Iterations affected: 0 (found on 2026-11-23 by the orchestrator lane `lane/ready-1124`)
Cost to date on this criterion: $0.00

## Current text

Task 1.1:

> Run it on the loop host for 30 cold preparations and write the median and 90th percentile with `MEASURED <date>` into this change's proposal as the baseline.

Task 7.1:

> Write the numbers with `MEASURED <date>` into the proposal and `docs/agents/measurements.md` if the repo keeps one.

## Why the lane cannot satisfy it

The proposal is approved. The owner's brief of 2026-11-24 for this lane
forbids editing an approved proposal, specs or `contract.yaml`. The
baseline of task 1.1 was written into the proposal by the loop on
2026-11-15 (commit `024d1208a5`) and again on `lane/warm-build-1120`
(commit `8c6ddf5143`); neither reached `main`.

## Fault layer

Tasks

The tasks ask for an edit of approved text, which a lane may not make.

## Proposed replacement

Task 1.1:

> ... write the median and 90th percentile with `MEASURED <date>` into `docs/agents/measurements.md` as the baseline.

Task 7.1:

> Write the numbers with `MEASURED <date>` into `docs/agents/measurements.md`.

Both measurements are there now, under "From warm loop worktrees".

## Behavior change?

**NO**

Where a measurement is recorded; no code.

## Blast radius

contained
Capabilities affected: none

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md (the two sentences above, on acceptance)
- [ ] design.md

## Alternatives considered

- Edit the proposal's Evidence as the tasks say. Rejected: the brief forbids it; a person may still do it on acceptance.
- Leave the measurements unrecorded. Rejected: task 7.1 is the change's proof.

## Decision

By:
Date:
Rationale:
