# SCR-003: contract.yaml names a test file for accounts/FR-061/S1 that was never created

Status: accepted
Decision: accepted (orchestrator, standing permission 1, 2026-11-06); see `## Decision`.

## Trigger

Signature: contradiction
Criterion: accounts/FR-061/S1
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> ```yaml
>   - id: accounts/FR-061/S1
>     test: test/lagrange/accounts/sign_in_policy_password_test.exs
>     app: lagrange_kernel
> ```

## Why the loop cannot satisfy it

The scenario is proven, and tagged `@tag scenario: "accounts/FR-061/S1"`, in
`packages/lagrange_kernel/test/lagrange/accounts/sign_in_password_policy_test.exs`.
No file named `sign_in_policy_password_test.exs` exists, so the grader and
`ops/scripts/archive-ready.sh` report the scenario's test as missing and
the change cannot be archived. The words of the file name were written in
the other order than the file that carries the test.

## Fault layer

Contract

## Proposed replacement

> ```yaml
>   - id: accounts/FR-061/S1
>     test: test/lagrange/accounts/sign_in_password_policy_test.exs
>     app: lagrange_kernel
> ```

## Behavior change?

**NO**

The same test proves the same scenario. Only the path in the contract
changes to the file that exists.

## Blast radius

contained
Capabilities affected: accounts

## Downstream regeneration required

- [x] contract.yaml
- [ ] specs/<capability>/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for accounts/FR-061/S1

## Alternatives considered

Renaming the test file to the contract's name: rejected, because the file
holds several password-policy tests under the name the package already
uses, and a rename would only move the mismatch to the tasks' `Caught-by:`
lines.

## Decision

By: orchestrator, standing permission 1
Date: 2026-11-06
Status: accepted

Rationale: The row for `accounts/FR-061/S1` names the file that holds and keys the test. The patch `003-fr-061-s1-test-path.contract.patch` carries the exact hunk. The same test proves the same scenario, so this is contract text only. The orchestrator applies the patch to `contract.yaml`,
which is read-only to the lane.
