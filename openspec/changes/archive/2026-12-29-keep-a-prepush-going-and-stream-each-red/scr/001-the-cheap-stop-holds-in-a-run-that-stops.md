# SCR-001: the cheap stop holds only in a run that stops at its first red

Status: accepted

Recommended: accept; the design already says `testing/FR-1308/S3` no longer holds, and no delta says so.

## Trigger

Signature: contradiction
Criterion: `testing/FR-1308`
Covers: contract.yaml#testing/FR-1308/S3
Iterations affected: 0 (found while archiving the backlog, 2026-12-29)
Cost to date on this criterion: $0.00

## Current text

> SHALL start no further step, whatever `GATEHOUSE_KEEP_GOING` says

## Why the loop cannot satisfy it

`testing/FR-1832` makes going on the default, and `Gatehouse.Gates.Cheap.stops?/1` reads the same switch. `testing/FR-1308` was still in an open change when this one was written, so the design named the conflict and the delta left it out. It is a living requirement now.

## Fault layer

Spec

## Proposed replacement

> When a step of the prepush cheap stage fails in a run that stops at its first red (`testing/FR-1832`), the gate SHALL ... start no further step. S3: `--stop-at-first-red` stops the run whatever `GATEHOUSE_KEEP_GOING` its environment holds.

## Behavior change?

**NO**

The code has behaved so since task 1.1.

## Blast radius

local
Capabilities affected: testing

## Decision

By: orchestrator as the person (standing grant 1)
Date: 2026-12-29
Rationale: The text is narrowed to what the approved design decided and the code does.
