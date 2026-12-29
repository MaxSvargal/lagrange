# SCR-001: coding-loop/FR-10323 forbids two overlapping claims that coding-loop/FR-403 now lets stand

Status: accepted

Covers: contract.yaml#coding-loop/FR-10323/S1

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-10323/S1`
Iterations affected: task 1.4 of this change
Cost to date on this criterion: not measured

## Current text

> `Lagrange.Loop.Claims.claim_all/4` SHALL read the live claims again after it pushed its refs and, when a change it did not hold before has locks that overlap another live claim, release the changes it newly took

## Why the loop cannot satisfy it

`coding-loop/FR-403` was changed after this change was built: every start path takes a change whatever claims its work overlaps (`start-every-change-and-leave-asks-to-the-end`, commit 551b18e7d3). That commit removed the second read from `claim_all/4` and the test of S1. The half about `FETCH_HEAD` stands, with its test.

## Fault layer

Spec

## Proposed replacement

Keep the second half of the requirement and S2; drop S1.

## Decision

By: orchestrator, under items 1 and 12 of the owner's standing permissions
Date: 2026-12-29
Rationale: the later approved rule lets overlapping changes run together, so S1 describes behaviour the platform no longer has; the text is narrowed to what the code and its test do.
