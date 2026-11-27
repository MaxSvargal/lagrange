## Why

A heavy run keeps its seat until it ends, even when it is down to one
lane or to serial reruns with most cores idle. On the check host an Axonn
prepush held the seat about 7000 s with two lanes or fewer, and a Lagrange
prepush of about four minutes queued behind it for 9885 s (see
`## Evidence`; the seat is `packages/gatehouse/lib/gatehouse/heavy_run/seat.ex`).

## What Changes

- **An idle run lets one queued run in (`testing/FR-1512`).** While a
  heavy run has no waiting lane, runs two lanes or fewer (or only its
  reruns), and at least half the seat's cores are idle, the queue admits
  the next queued run beside it. The guest run runs under the same load
  ceiling (`testing/FR-1420`) as any lane. At most one guest at a time.
- The queue's status names the guest and the run it shares with.

## Non-Goals

- Turns between products (`take-heavy-run-turns-across-a-hosts-products`).
- Splitting a run's own lanes or reruns.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1512` (added).

## Impact

- gatehouse: `Gatehouse.HeavyRun.Seat` and `Gatehouse.HeavyRun.Queue`
  (admission), reading the lane board's idle state that
  `Gatehouse.Tests.Lanes` already prints.

## Metric

ESTIMATED: a short run queued behind a long one waits at most the long
run's busy phase, not its whole length: up to 9885 s in the measured case,
0 s when nothing queues. Measured by task 3.1. Falsified if a run queued
while the holder shows one lane and 12 or more idle cores still waits for
the holder's end.
