# SCR-001: the park ratio of FR-031 and FR-1944 still holds a stream that FR-1958 keeps running

Status: accepted

Recommended: accept; a stream over `park_ceiling` gets one fix item `stream:park:<name>` and no hold, in `coding-loop/FR-031` and `coding-loop/FR-1944` as in `coding-loop/FR-1958`.

<!-- Written by the lane implementing make-the-loops-self-healing. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-031/S2`, `coding-loop/FR-031/S5`, `coding-loop/FR-1944/S2` against `coding-loop/FR-1958/S3`
Iterations affected: task 3.1
Cost to date on this criterion: $0.00

## Current text

> the loop SHALL hold when the median tokens per converged task exceeds
> `cost_ceiling`, or the share of own parks exceeds `park_ceiling`
> (default 0.3) [...] A share breach where one change owns more than half
> of the window's own parks SHALL place the hold `breaker:<change>` on that
> change alone, and any other breach SHALL place `stream:<name>`

> - **THEN** the hold `stream:<name>` is placed naming 0.4 and 0.3

> - **THEN** the stream is held naming 0.4 of its last 10 tasks

## Why the loop cannot satisfy it

`coding-loop/FR-1958` says the `park_ceiling` ratio SHALL open one fix item
per stream and SHALL NOT place a hold (design D4: 3985 change-hours held, no
harm prevented). `coding-loop/FR-031/S2` and `S5` and
`coding-loop/FR-1944/S2` say the same ratio places a hold. Both cannot hold
for one stream on one tick.

## Fault layer

Spec

## Proposed replacement

The MODIFIED `coding-loop/FR-031` and `coding-loop/FR-1944` in
`specs/coding-loop/spec.md` of this change: only the cost ceiling holds; a
share of own parks over `park_ceiling` opens the fix item
`stream:park:<name>` naming the share and its ceiling, places no hold and
leaves every change of the stream startable.

## Behavior change?

**YES**

A stream whose own parks exceed `park_ceiling` keeps starting; before, it was
held until a person resumed it or the hold expired.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] specs/coding-loop/spec.md: MODIFIED `coding-loop/FR-031` (text, `S2`, `S5`) and `coding-loop/FR-1944` (title, `S2`), based on the deltas of `probe-a-held-stream-and-skip-host-faults` and `keep-every-startable-change-running-and-alert-every-silent-stop`, which archive first
- [x] tasks.md: task 3.1's note
- [ ] contract.yaml: the scenarios `coding-loop/FR-031/S2`, `S5` and `coding-loop/FR-1944/S2` (orchestrator, person step)
- [ ] tests: `stream_cost_test.exs` FR-031/S2, the FR-031/S1 resume test that parks 10 of 10, the "no converged task in the window" test's last line, and `stream_coder_parks_test.exs` FR-1944/S2 (orchestrator, person commit under test_integrity)

## Alternatives considered

- Keep the hold and drop FR-1958's "SHALL NOT place a hold". Rejected: the
  census shows the park holds stopped work for hours and prevented no harm,
  and the product rule ranks a running loop with a fix item above a stop.
- Keep `breaker:<change>` for one change at fault. Rejected: it is the same
  park ratio, so it stops the same work for the same non-harm.

## Decision

By: orchestrator (standing grant item 12, contained)
Date: 2026-12-03
Rationale: FR-1958 decision (a): a parking stream gets a fix item, not a hold; the cost ceiling still holds.
