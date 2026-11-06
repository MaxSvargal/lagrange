# SCR-001: `platform/FR-101` opens the deprecation window from git age and ignores the `Removed after` date

Recommended: the window opens at the later of the 30-day git age and the row's `Removed after` date.

Status: accepted
Decision: accepted, the later of the two (owner, 2026-11-06); see `## Decision`.

## Trigger

Signature: contradiction
Criterion: `platform/FR-101` (item 90 of `close-the-ratchet-and-surface-follow-ups`)

## Current text

> A published row SHALL leave only when an upgrader rewrites its callers or when it has carried a deprecation for at least 30 days.

## Why the loop cannot satisfy it

A deprecation that names a later `Removed after` date is removable after 30 days by the text, so a caller promised one date loses the function earlier.

## Fault layer

Spec

## Proposed replacement

> ... or when it has carried a deprecation for at least 30 days and its `Removed after` date, when it names one, has passed.

## Behavior change?

**YES**

A row with a later `Removed after` date stays until that date.

## Blast radius

contained
Capabilities affected: platform

## Alternatives considered

- Read only the `Removed after` date. Rejected: a deprecation without one would never open.

## Decision

Decided 2026-11-06: accepted (owner, 2026-11-06). The window opens at
the later of 30 days of deprecation and the row's `Removed after` date,
when it names one. Applied to this change's `specs/platform/spec.md`:
`platform/FR-101` is still ADDED by this change, so its text is amended
in place rather than in a MODIFIED block, which `openspec validate`
refuses beside an ADDED one, and it gains `platform/FR-101/S3`, listed
in `proposed/contract.yaml`. `Gatehouse.PackageSurface.Api` takes the
date from the deprecation at the 30-day-old commit and at `HEAD`, the
later of the two, so a date moved later is kept. Task 4.2 records the
tests and their fault injection.
