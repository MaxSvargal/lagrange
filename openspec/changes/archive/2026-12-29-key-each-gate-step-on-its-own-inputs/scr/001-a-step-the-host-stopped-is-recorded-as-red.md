# SCR-001: A step the host stopped for another timed-out call is recorded as a red of the code

Status: accepted

Recommended: a) rerun any timed-out call while the host stalls, and end a second one as the host's.

## Trigger

Signature: gap
Criterion: `gates/FR-033`
Iterations affected: the proof of main of 5e1481cf on host 178 (2026-12-23)
Cost to date on this criterion: Credo's output process timed out after 5 s while the run slice stood at its memory limit (pressure `some avg60` 97), and nobody knew for a day whether main was red.

## Current text

> a second such end, and any other end, SHALL be the step's own.

## Why the loop cannot satisfy it

A call to any process times out on a stalled host. The owner's brief of 2026-12-24 asks that a step the host stopped is retried once and never recorded as a red of the code.

## Fault layer

Spec

## Proposed replacement

a) Add to `gates/FR-033`: "A step that ends with an exit on a timed-out call to any other process SHALL also run once more while the host, or the gate's own memory group, stalls (CPU pressure `some avg60` at or over 20, or memory pressure `some avg60` at or over 5). A step whose last end is a timed-out call while the host stalls SHALL end `environment`." S3 gains "and the host does not stall". Add to `deployment/FR-294`: "One check of main at a time SHALL run in `check.slice`, with its own CPU weight and a memory floor held on every slice above it, under the proof ceilings. A run that ends 75 or 137 SHALL run once more, and one that ends so again with no failed step SHALL be recorded `lost`."
b) Leave the text; a stalled host records reds.

## Behavior change?

**YES**

Already in lane lgproof-1224 as the owner's brief asks.

## Blast radius

contained
Capabilities affected: gates, deployment

## Downstream regeneration required

- [ ] contract.yaml of this change
- [ ] specs/gates/spec.md, and the delta of `deployment/FR-294`
- [ ] scenario tags on the tests of `gates_test.exs`, `loop_host_prepush_queue_test.exs` and `loop_host_watch_floor_test.exs`

## Alternatives considered

Rerunning every timed-out call: a real deadlock would cost two runs on a calm host.

## Decision

By: orchestrator, under grant 12 of 2026-11-13
Date: 2026-12-24
Option: (a)
Rationale: a stall of the host is no fault of the code; the rerun is bounded to one and runs only while the host stalls. The edits of the change's spec delta and contract.yaml stay a person step.
