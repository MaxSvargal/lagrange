# SCR-001: `platform/FR-101` opens the deprecation window from git age and ignores the `Removed after` date

Recommended: the window opens at the later of the 30-day git age and the row's `Removed after` date.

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
