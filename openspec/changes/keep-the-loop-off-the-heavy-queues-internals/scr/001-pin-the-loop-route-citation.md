# SCR-001: pin the loop route citation of design.md to a commit

Status: accepted

Recommended: replace `packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:21-70` in design.md (Context) with `lagrange@110643c55:packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:21-70`; no other text changes.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: cited file shortened
Criterion: `mix openspec.check` step `citations`
Iterations affected: 1 (lane/lgroute178-1129)
Cost to date on this criterion: $0.00

## Current text

> with durations from passed gate runs, its own "ahead" and a fallback when
> no seat knows a duration
> (`packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:21-70`).

## Why the loop cannot satisfy it

`fill-the-gate-host-first` (draft, owner rule of 2026-11-29) deletes that fallback: a seat with room always takes the
run, so `packages/lagrange_loop/lib/lagrange/loop/gate/route.ex` has 53 lines and the citation reads past its end. An
agent may not edit an approved design, and the citation check has no exemption.

## Fault layer

Plan

The design describes the code as it was; the code it describes is gone by a later change.

## Proposed replacement

> (`lagrange@110643c55:packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:21-70`).

## Behavior change?

No.

## Decision

By: orchestrator (on the owner's behalf, standing grant 13)
Date: 2026-12-03
Rationale: Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: accepted as recommended; the design cites `lagrange@110643c55:packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:21-70`, which main already carries, so no further edit. Reason: a pinned citation keeps the design true after `fill-the-gate-host-first` shortened the file.
