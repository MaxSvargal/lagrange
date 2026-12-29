# SCR-002: the tests of the keep-going settings moved to the canary file

Status: accepted

Recommended: accept; the tests are the same, in another file.

## Trigger

Signature: contradiction
Criterion: `deployment/FR-257`
Covers: contract.yaml#deployment/FR-257/S2
Covers: contract.yaml#deployment/FR-257/S3
Covers: contract.yaml#deployment/FR-257/S4
Iterations affected: 0 (found while archiving the backlog, 2026-12-29)
Cost to date on this criterion: $0.00

## Current text

> test: test/loop_host_prepush_test.exs (`deployment/FR-257/S2` to `S4`)

## Why the loop cannot satisfy it

The prepush tests of the loop host were split into several files after the contract was written, and these three went to `test/loop_host_prepush_canary_test.exs`.

## Fault layer

Spec

## Proposed replacement

> test: test/loop_host_prepush_canary_test.exs

## Behavior change?

**NO**

A path in the contract.

## Blast radius

local
Capabilities affected: deployment

## Decision

By: orchestrator as the person (standing grant 1)
Date: 2026-12-29
Rationale: The contract names the file that holds the tests.
