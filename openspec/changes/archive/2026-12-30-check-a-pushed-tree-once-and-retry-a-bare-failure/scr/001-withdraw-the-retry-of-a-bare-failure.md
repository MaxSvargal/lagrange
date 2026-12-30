# SCR-001: withdraw the retry of a bare failure

Status: accepted

Covers: contract.yaml#gates/FR-066/S2
Covers: contract.yaml#gates/FR-066/S3

Recommended: accept.

## Trigger

Signature: no test carries `gates/FR-066/S2` or `S3`; the hook has no retry
Criterion: `gates/FR-066/S2`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

> a non-trunk push checks each pushed tree once and retries a bare failure once
>
> When a run exits non-zero and printed no finding line, the hook SHALL print `pre-push: openspec.check exited <code> with no finding; retrying once` and run it once more; a second failure SHALL fail the push naming both exits. A run that printed a finding SHALL fail the push without a retry.
>
> #### Scenario: a bare failure is retried once {#gates/FR-066/S2}
> - **GIVEN** a stub check that first exits 137 with no output, then exits 0
> - **WHEN** a non-trunk push runs the hook
> - **THEN** the hook prints the retry line naming 137 and the push goes on
>
> #### Scenario: a finding is not retried {#gates/FR-066/S3}
> - **GIVEN** a stub check that exits 1 printing one finding under `failed:`
> - **WHEN** a non-trunk push runs the hook
> - **THEN** the push fails after one run and the finding is printed

## Why the loop cannot satisfy it

`gates/FR-1998`, landed after this change was built, lets a branch push go on whatever the check exits and prints its output. A retry would decide nothing, and S3 (a finding fails the push) contradicts it. The retry and its tests were removed with that change.

## Fault layer

This change's specification. The hook follows the later requirement.

## Proposed replacement

> a non-trunk push checks each pushed tree once
>
> The requirement ends after the sentence on when `mix openspec.check` runs. S2 and S3 are withdrawn; S1 stays.

## Behavior change?

**NO**. The living hook already behaves this way. `gates/FR-1998/S1` proves that a bare failure and a finding are each printed once and the push goes on.

## Blast radius

contained. Capabilities affected: gates (`gates/FR-066` before it reaches the living spec).

## Downstream regeneration required

- [x] specs/gates/spec.md
- [x] contract.yaml: S2 and S3 leave it, through the approval of the narrowed contract
- [x] tasks.md: task 2.1 records the withdrawal

## Decision

By: orchestrator (standing permissions items 1 and 12)
Date: 2026-12-30
Rationale: A push that no longer fails on a finding needs no retry. The obligation passed to `gates/FR-1998`, whose test covers both cases.
