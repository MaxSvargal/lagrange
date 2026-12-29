## Why

The RESHER loop closed no task in about 12 sessions of change 08: each
coder turn was halted far below its 220000-token context budget (peaks
40k to 100k), and each halt parked with "overflowed: choose, no
estimate of the rest" for a person. The halt comes from the session
spend cap of `coding-loop/FR-285`, which counts a call once per stream
event rather than once per call, so a turn whose calls sum to 2.05M
tokens is stopped as if it had reached the 4.4M cap; the overflow rule
then finds no closing note and always asks a person. Evidence is in
design.md.

## What Changes

- The spend cap counts each model call once, by its message id, the
  same sum the turn event reports.
- A turn halted by the cap parks `blocked` naming the sum and the cap,
  as `coding-loop/FR-285` says; its overflow event names the kind
  `total`, not `hard`.
- A turn halted at the context budget with no closing note, whose kept
  tree holds no more blocking findings than `repairs`, continues once in
  a fresh session from the kept tree with the handoff, instead of
  parking for a person. A second such halt of the same task parks
  `choose` as today.

## Non-Goals

- The task `{tokens: N}` estimate. The overflow rule reads the rest's
  estimate from the closing note, never the task's estimate, so a
  missing task estimate does not cause these parks.
- The same-ask hold across runs: `answer-the-loops-repeated-asks-by-rule`
  owns it.
- Raising `session_spend` or `session_tokens`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-376` (the spend cap counts a call
  once and names its kind) and `coding-loop/FR-377` (a note-less halt at
  the context budget continues once).

## Impact

- `lagrange_loop`: `Lagrange.Loop.Runner` (the turn's call counter, the
  overflow outcome) and `Lagrange.Loop.Agent.Stream` (one context per
  message id while the stream runs).

## Consumers

- RESHER: through `packages/lagrange_loop/lib/lagrange/loop/runner.ex`,
  a coder turn on its loop host runs until its real spend reaches the
  cap, and a note-less halt continues once before it asks a person.
  Cost: one set of seen message ids per turn.
  Escape hatch: `loop: [session_spend: nil]` turns the cap off, and
  `loop: [repairs: 0]` stops the continue.
- Reelsberry, Axonn: the same.
  Cost: as for RESHER.
  Escape hatch: as for RESHER.
