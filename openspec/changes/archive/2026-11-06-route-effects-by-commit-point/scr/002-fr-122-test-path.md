# SCR-002: contract.yaml names a test file for platform/FR-122/S1 and S2 that was never created

Status: accepted

## Trigger

Signature: contradiction
Criterion: platform/FR-122/S1
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> ```yaml
>   - id: platform/FR-122/S1
>     test: test/lagrange/outbox/signal_listeners_test.exs
>     app: lagrange_kernel
>   - id: platform/FR-122/S2
>     test: test/lagrange/outbox/signal_listeners_test.exs
>     app: lagrange_kernel
> ```

## Why the loop cannot satisfy it

Both scenarios are proven, and tagged `@tag scenario: "platform/FR-122/S1"`
and `"platform/FR-122/S2"`, in
`packages/lagrange_kernel/test/lagrange/outbox/signal_listing_test.exs`.
No file named `signal_listeners_test.exs` exists, so the grader and
`ops/scripts/archive-ready.sh` report the scenarios' test as missing and
the change cannot be archived. The contract was written with the name of
the listener check (`ops/baselines/signal_listeners.tsv`); the test file
was named for what it lists.

## Fault layer

Contract

## Proposed replacement

> ```yaml
>   - id: platform/FR-122/S1
>     test: test/lagrange/outbox/signal_listing_test.exs
>     app: lagrange_kernel
>   - id: platform/FR-122/S2
>     test: test/lagrange/outbox/signal_listing_test.exs
>     app: lagrange_kernel
> ```

The exact hunk is `002-fr-122-test-path.contract.patch`; it passes
`git apply --check`.

## Behavior change?

**NO**

The same tests prove the same scenarios. Only the path in the contract
changes to the file that exists.

## Blast radius

Two rows of this change's `contract.yaml`. Nothing else names the path.

## Alternatives considered

Renaming the test file to the contract's name: rejected, because the file
is the listing test the tasks' `Caught-by:` lines already name, and a
rename would only move the mismatch.

## Decision

By: orchestrator
Date: 2026-11-06
Rationale: Accepted 2026-11-06 by the orchestrator under standing permission 1
(behaviour-neutral: the contract now names the file where the FR-122
scenarios already live, signal_listing_test.exs, tags S1 and S2).
