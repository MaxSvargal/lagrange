# SCR-001: an answered restart does not count toward the daily ceiling of coding-loop/FR-570

Status: rejected

Recommended: accept; an answer is new input a person or the orchestrator gave, so the starts before it say nothing about the change after it.

<!-- Written by a lane agent implementing task 2.1. -->

## Trigger

Signature: gap
Criterion: `coding-loop/FR-2152/S2`, against `coding-loop/FR-570`
Iterations affected: 1 (lane/lgheal-1224)

## Current text

> **THEN** the head counts 1 stall and retries, and no person item opens

`coding-loop/FR-570` holds a change whose newest loop stalled once `failed_retries` plus one of its loops followed a failed or stalled one in 24 hours.

## Why the loop cannot satisfy it well

With the default of 2 retries, a change whose third stall is answered has started three times after a stall within the day once the answered restart runs. When that restart stalls and the base moves, `Lagrange.Loop.Failures.ceiling/3` holds the change until the oldest start leaves the window, up to 24 hours, although `Lagrange.Loop.Stalls` counts one stall and would retry. Seen in the first form of the S2 test: "it started 3 times in 24 hours after a failure, at the ceiling of 3".

## Proposed text

In `coding-loop/FR-570`: the ceiling SHALL count only the starts after the newest loop that an answer started (`watch_started` with `answers`), and that start itself SHALL NOT count.

## Interim

The ceiling is unchanged, since it is a guard on spend. S2 holds for a change answered before its last retry; past that the ceiling still delays the retry and names its end in the wait line and in one `ceiling:` item.

## Decision

By: orchestrator, under grant 13 of 2026-11-14
Date: 2026-12-24
Rationale: the ceiling is a guard on spend, and an answer the steward gives by itself would reset it without a person. The interim behaviour stays: an answered change past its last retry waits at most 24 hours, its wait line and one item name the end, and `run CHANGE` starts it at once.
