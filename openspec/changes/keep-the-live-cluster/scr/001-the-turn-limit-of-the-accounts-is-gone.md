# SCR-001: The turn limit a converge sets no longer exists

Status: accepted

Recommended: drop `deployment/FR-375` and task 2.1 from this change.

## Trigger

Signature: contradiction
Criterion: `deployment/FR-375`
Iterations affected: none
Cost to date on this criterion: $0.00

## Current text

> The `loop_host` role SHALL, on every converge after the owner's checkouts are set up, set the loop's limit of turns at once to the sum of `turns` over the rows of `lagrange_loop_claude_accounts` that define it

## Why the loop cannot satisfy it

`start-work-by-server-load-only` made an account a sign-in only
(`coding-loop/FR-1923`): a row carries no `turns`, and the role sets no turn
limit from the rows. It deleted `turns.yml`, its import and the `turns` of the
account fact. `packages/lagrange_host/test/loop_host_turns_test.exs`, which
this change's contract names, now holds the role's side of
`coding-loop/FR-1923/S1`.

## Fault layer

Spec

## Proposed replacement

> Remove `deployment/FR-375` with `S1` and `S2`, their contract rows, task 2.1, and the check of `turns: 32` in task 3.2.

## Behavior change?

**YES**

A converge sets no turn limit. It already sets none since
`start-work-by-server-load-only` landed.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/deployment/spec.md
- [ ] tasks.md (2.1 and the last check of 3.2)
- [x] tests for `deployment/FR-375`: none is left

## Alternatives considered

Keep the limit with the sum written as a number of the inventory: the owner
removed every count of accounts from the limits, and servers' room decides.

## Decision

By: the approval of `start-work-by-server-load-only`, whose task 2.3 asks for this record
Date: 2026-12-29
Rationale: The approved change deletes the requirement's code and its subject.
