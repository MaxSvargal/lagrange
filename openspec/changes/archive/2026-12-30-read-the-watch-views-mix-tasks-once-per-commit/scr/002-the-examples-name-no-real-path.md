# SCR-002: the fixture examples name no path of this repository

Status: accepted

Recommended: accept; the scenarios say the same without a path a reader cannot open.

## Trigger

Signature: `mix openspec.check` refuses the living spec after the archive
Criterion: `coding-loop/FR-417/S3`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

> a commit that deletes `lib/mix/tasks/fixture.check.ex`
>
> an untracked `lib/mix/tasks/fixture.new.ex` is written

## Why the loop cannot satisfy it

The step `spec refs` reads a backticked path in a living spec as a file of this repository. These two exist only in the fixture repository the test builds.

## Fault layer

Specification text. The behaviour and its tests are right.

## Proposed replacement

> a commit that deletes the file defining that task
>
> an untracked file defining that task is written

## Behavior change?

**NO**. `watch_defined_cache_test.exs` proves the same two scenarios.

## Blast radius

isolated. Capabilities affected: coding-loop (wording of S3 and S4).

## Downstream regeneration required

- [x] specs/coding-loop/spec.md
- [x] contract.yaml and tasks.md: none

## Decision

By: orchestrator (standing permissions item 1, no behaviour change)
Date: 2026-12-30
Rationale: Two example paths become words. No obligation, test or task changes.
