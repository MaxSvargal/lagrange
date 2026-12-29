# SCR-004: CPU pressure holds a loop's turns on a host with idle cores

Status: accepted

Recommended: a) hold a turn on idle cores and memory, not on CPU pressure.

## Trigger

Signature: wrong_bound
Criterion: `testing/FR-9330`, `coding-loop/FR-9333`
Iterations affected: every loop of the check host, 2026-12-27 to 2026-12-29
Cost to date on this criterion: MEASURED 2026-12-29 06:18 MSK on 178, run 974193bf had waited 33 minutes for a turn at CPU pressure 27.11; over ten seconds the host's cores were 22% idle (14 of 64), 17% stolen. The journals of the day before hold 23 such five-minute waits.

## Current text

> CPU pressure `some avg60` at or over 20; idle vCPUs, the vCPUs times the idle share

## Why the loop cannot satisfy it

`some avg60` counts the time in which any task waited for a core. With a
dozen lanes and three seats at work some task nearly always waits, so the
bound of 20 is passed for hours while cores stand idle. The lanes that make
the pressure are not held by it (`@cpu_kinds` leaves `lane` out since
2026-12-21), so only the loops, which should come first, stand still. A turn
waits on its model; its builds and tests run on seats that are admitted by
their own reading, as SCR-001 and the IO exemption of a turn already say.

## Fault layer

Spec

## Proposed replacement

a) "for a `gate` or `heavy` start CPU pressure `some avg60` at or over 20". A
   turn is still held while less than one core is idle, and by memory.
b) A higher pressure bound for a turn: another number to tune, that says as
   little about free cores as 20 does.

## Behavior change?

**YES**

Turns start on a busy host that has an idle core.

## Blast radius

contained
Capabilities affected: testing, coding-loop

## Downstream regeneration required

- [x] specs/testing/spec.md of this change, FR-9330 and its scenario S1
- [x] specs/coding-loop/spec.md of this change, FR-9333/S1: the host without an idle core in place of the pressure
- [x] the assertions of both scenarios in `room_test.exs` and `room_host_test.exs`

## Decision

By: orchestrator, under the owner's standing grants 12 of 2026-11-13 (contained) and 24 of 2026-12-04 (dynamic caps by measured resources)
Date: 2026-12-29
Rationale: option a; the reading of idle cores answers the question the pressure bound was meant to answer, and the bounds of builds and tests stay as they are.
