# SCR-001: an answer waits through the watch's delivery, not in the command

Status: accepted

Recommended: accept; the base already records an answer and returns (`coding-loop/FR-461`), and the watch delivers it in a counted unit of the run slice within the room (`coding-loop/FR-462`), so the answer's wait is that delivery queue, marked `queued` on the item.

<!-- Written by the lane implementing count-every-run-unit-against-the-turns-limit. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-553` and its scenarios `S1`, `S2` and `S4`,
design D3, against `coding-loop/FR-461` and `coding-loop/FR-462`
(`hand-an-answer-back-to-the-watch`, tasks 1.1 and 2.1 done on the base)
Iterations affected: tasks 2.1 and 2.2
Cost to date on this criterion: $0.00

## Current text

> A loop run, an answer to a parked run, or a decided run's answer started
> outside the watch SHALL run in a scope unit of `lagrange-runs.slice` ...
> When the room of `coding-loop/FR-552` is 0, it SHALL start no coder turn
> and no gate, SHALL print one line naming the runs in flight and the
> limit, and SHALL start on the first read of the room that finds a slot

Design D3: `Decide`'s default run effect starts `mix lagrange.loop answer
RUN --decided` as a transient service unit in the slice.

## Why the loop cannot satisfy it

The design reads a base where `answer` and `Decide`'s run effect call
`Runner.answer/4` in the caller's process. On the base they no longer do:
`answer` records the decision and returns at once (`FR-461/S1` asserts it
returns within seconds with no agent start), and each watch tick delivers
recorded answers in `lagrange-answer-<run8>` units in the slice, within the
room the limit leaves (`FR-462/S1`). A command that blocks for a slot breaks
`FR-461/S1`; a `Decide` effect that starts its own unit delivers the answer
twice, once there and once by the watch.

## Fault layer

Spec

## Proposed replacement

> A loop run started outside the watch SHALL run in a scope unit of
> `lagrange-runs.slice` named `lagrange-loop-run-<id>`, so
> `coding-loop/FR-552` counts it while it runs, and SHALL wait for a slot
> before it starts, oldest waiter first. An answer to a parked run, by
> `answer` or by a decision, SHALL be recorded and delivered by the watch
> (`coding-loop/FR-462`); when the room is 0, `answer` SHALL print one
> line naming the runs in flight and the limit. With `--no-wait` and no
> room, `run` and `answer` SHALL exit 75 after that line, and `answer`
> SHALL record nothing. A decided run's item SHALL read `queued` under
> `delivery` until a delivery unit takes it.

S1: THEN the command prints the line and `answer recorded`, the watch
starts no delivery while both units run, and starts R's delivery unit
after one ends. S4: THEN the decision is recorded, R's item reads
`queued`, no delivery starts while the loop unit runs, and R's delivery
unit starts after it ends.

## Behavior change?

**NO** for `answer` against the base: it still records and returns. The
`run` scope and wait are as proposed.

## Decision

By: orchestrator (standing permissions item 1, no behaviour change)
Date: 2026-12-30
Rationale: The delivery through the watch is what the base does and what S1 to S4 test. The delta now carries the proposed text.
