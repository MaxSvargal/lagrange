# SCR-001: no scenario grades a call's output growing across its events

Status: accepted

Recommended: accept; add the scenario below to `coding-loop/FR-376` and to `contract.yaml`, then grade it with a test.

## Trigger

Signature: missing coverage
Criterion: `coding-loop/FR-376`, design D5
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

Design D5: "a call weighs its input classes once and its output at the
largest figure its events reported." Scenarios `coding-loop/FR-376/S1`
to `S4` and `coding-loop/FR-453/S1` to `S3` use events of one call with
equal or no output figures, so no test can fail on how output is counted
when it grows.

## Why the loop cannot satisfy it

A test needs a scenario id to protect, and the approved contract has
none for D5. Contract files are read-only for the lane.

## Fault layer

Spec

## Proposed replacement

Add to `coding-loop/FR-376`:

#### Scenario: output grows within a call {#coding-loop/FR-376/S6}
- **GIVEN** default weights and a stream fixture of one message id with three assistant events sharing input 1000, cache creation 2000 and cache read 100000, whose output tokens are 10, 40 and 120
- **WHEN** the stream's calls are read and a coder turn runs on that stream
- **THEN** there is one call whose output is 120 (not 170, not 10), and the turn event's `weighted` is 14100

(1000 + 2000 x 1.25 + 100000 x 0.1 + 120 x 5 = 14100; summing gives 14350, keeping the first gives 13550.)

## Behavior change?

**NO**

The text of D5 already requires it; this only adds the grading scenario.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] contract.yaml (`coding-loop/FR-376/S6`)
- [x] specs/coding-loop/spec.md
- [x] test for `coding-loop/FR-376/S6`

## Alternatives considered

- Put the test under `coding-loop/FR-453/S1`: rejected, S1 has one event.

## Decision

By: person (standing permission 13; owner 2026-11-14: "continue fully autonomously, accept all proposals and agree on my behalf")
Date: 2026-11-15
Rationale: design D5 already requires the output at its largest figure; S6 only grades it, and its figures check (14100 against 14350 summed and 13550 first).
