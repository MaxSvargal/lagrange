# SCR-001: task 2.1 measures 7 days of seat ticks that the loop host never recorded

Status: accepted

Recommended: run the measurement of task 2.1 seven days after 178 records its first `seat_tick`, not before 1.1 lands.

## Trigger

Signature: verify-exit-3
Criterion: task 2.1 of `alert-a-seat-under-ninety-percent-busy` (the baseline of `coding-loop/FR-2132`'s metric)
Iterations affected: 0 (found by the orchestrator before the measurement ran)
Cost to date on this criterion: $0.00

## Current text

> 2.1 {no-behavior: a measurement} Before 1.1 lands, count the seat-hours of the 7 days before with a share under 90%
> and no `no_work` minute, from `mix lagrange.loop metrics`, as `MEASURED <date>` in `docs/agents/measurements.md`.
> Verify: the figure and the command are written there.

## Why the loop cannot satisfy it

MEASURED 2026-12-11 by the orchestrator on 178: the loop store `lagrange_loop_gate` holds 0 `seat_tick` events from
2026-11-13 to 2026-12-10. The watch records a tick only when the seat has `lanes`
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex:411`), and no `lanes` is set for 178's loops, in the host profile
or in either product's `loop:` settings. `metrics` sums those ticks (`coding-loop/FR-562`), so every seat-hour of the 7
days has no share at all; a count of zero would read as "no seat-hour under 90%", which is false. No 7 days of ticks
exist before 1.1 lands, and none will until the draft `count-a-seat-on-a-host-without-lanes` (`coding-loop/FR-2257`)
lands, or 178's row sets `lanes`.

## Fault layer

Plan

The task orders the measurement before a landing and assumes the data it reads exists. The requirement
`coding-loop/FR-2132` and its scenarios stand as written; only the order and the window of the baseline change.

## Proposed replacement

> 2.1 {no-behavior: a measurement} {needs: host 178} Seven days after 178's loop store records its first `seat_tick`
> event (after `count-a-seat-on-a-host-without-lanes` 1.1 runs there, or 178's inventory row sets `lanes`), count the
> seat-hours of those 7 days with a share under 90% and no `no_work` minute, from `mix lagrange.loop metrics`, as
> `MEASURED <date>` in `docs/agents/measurements.md`, with the date of the first tick. Verify: the figure, the first
> tick's date and the command are written there.

## Behavior change?

**NO**

The task is a measurement. No code, requirement or scenario changes; the item of `coding-loop/FR-2132` behaves the same
under both texts. Only when the baseline is taken changes, and 1.1 may land without it.

## Blast radius

contained
Capabilities affected: coding-loop (the metric baseline of this change only)

## Downstream regeneration required

- [ ] contract.yaml (no change)
- [ ] specs/coding-loop/spec.md (no change)
- [x] tasks.md (task 2.1 reworded as above)
- [ ] tests for `coding-loop/FR-2132` (no change)

## Alternatives considered

- Measure from the `gate_run` and `turn_waiting` events alone. Rejected: without tick records there is no target and
  no `no_work` minute, so the share and the condition of the count cannot be computed.
- Take the baseline from the Mac's store. Rejected: the Mac's profile sets `lanes` but its loop is off most days, and
  the metric is about the loop host.
- Drop the baseline. Rejected: the change's metric needs one to judge the item.

## Decision

By: orchestrator
Date: 2026-12-11
Rationale: process only; the measurement waits for data (as recommended)
