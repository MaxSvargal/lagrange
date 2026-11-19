# SCR-001: the measured short run is not predicted short

Status: accepted

Recommended: hold tasks 2.1 to 3.2; replace the prediction by a cheap stage run before the host seat is taken (option 2 below), as a new draft, or close this change.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: premise falsified by evidence
Criterion: `testing/FR-1314` and `testing/FR-1315` (tasks 2.1, 3.1, 3.2)
Iterations affected: 0 (found by task 1.1 reading dev1, 2026-11-17)
Cost to date on this criterion: $0.00

## Current text

> A heavy run's predicted wall time SHALL be the median of the
> admitted-to-end seconds of the last 5 runs of the same product and
> command on this host that ended with exit 0 or 1, and a run with fewer
> than 3 such runs SHALL have no prediction.

> A run with no prediction, or one at or above the threshold, SHALL never
> take a short seat.

Design D2: "The prediction reads the product's queue tickets on this host".

## Why the loop cannot satisfy it

It can be built as written, but it would not have shortened the wait it
was written for, nor any wait on dev1 (design.md, Evidence, task 1.1):

- The 113 s RESHER run `beb2fd49` was short because its prepush step
  failed at 113 s on a text check. RESHER's prepush runs of the same day
  took 542 to 4,816 s, median near 3,600 s. A prediction from them is
  long, so the run waits as it did.
- The run's clone `resher-2` had no earlier prepush, so it would have had
  no prediction, which never takes a short seat.
- On dev1 `PREPUSH_QUEUE` is empty: every prepush holds its seats through
  `Gatehouse.HeavyRun.hold/3` and none writes a queue ticket, so the
  history of design D2 is empty for every run there.
- The Lagrange clones' recent prepush runs have medians of 2,300 s and
  more; none of the four clones would be predicted under 600 s.

So the metric's falsifier, a run predicted short that waited while a
short seat was free, could never fire, and the 40 minutes stay.

## Fault layer

Spec

The requirement targets runs whose whole proof is short; the measured
waste is a run that is red early. The fix is a different rule, not code.

## Proposed replacement

Option 2 (recommended), a new draft: before a prepush waits for a host
seat, it runs the cheap stage of `testing/FR-1309`
(`stop-a-prepush-at-its-first-cheap-red`) outside any seat; a cheap red
ends the run there, with no seat wait, and a green cheap stage then waits
for the seat and skips the steps it already passed on that tree. The
113 s run would have ended red in about 30 s with no wait.

## Behavior change?

**YES**

A red-early prepush ends before it waits for a host seat. A green one
waits as today.

## Blast radius

coupled
Capabilities affected: testing

## Downstream regeneration required

- [x] specs/testing/spec.md (`testing/FR-1314`, `testing/FR-1315` withdrawn or replaced)
- [x] contract.yaml (the seven scenario rows)
- [x] tasks.md (2.1 to 4.1)

## Alternatives considered

- Option 1: build as written. Rejected: no dev1 run would be predicted
  short (above), so it adds a seat kind and a role setting that change
  nothing measured.
- Option 3: predict from each clone's `gate_run` events, which exist on
  dev1, instead of queue tickets. Rejected alone: it fixes the empty
  history but still predicts RESHER near 3,600 s.
- Option 4: enable `PREPUSH_QUEUE` on dev1 so tickets exist. Rejected
  alone: same long prediction, and a queued prepush's ticket command
  holds its branch and sha, so no two runs share a command.

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: option 2; replaced by run-the-cheap-stage-before-a-seat-wait
