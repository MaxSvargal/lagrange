## Why

`spec_of()` in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:623` sent the caller's identity to the seat as `GIT_AUTHOR_*` and `GIT_COMMITTER_*`. Git reads those before any configuration, so each test that gives a repository its own `user.email` committed as the caller: `plan_approval_test.exs` (`coding-loop/FR-027/S1`, `S5`), `gatehouse_instruct_test.exs` (`verification/FR-9135/S1`) and `test_integrity_instruction_test.exs:88` were red on a seat and green elsewhere.

## What Changes

- **`deployment/FR-12274`: the identity goes as one record of the run's SPEC**, and the seat gives it to the command as its global git configuration, over the account's own. A repository that sets an identity keeps it; a commit in the sent tree still carries the caller's.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-12274` (added).

## Non-Goals

- A committer that differs from the author: a commit made on a seat carries the author's identity for both.

## Metric

`tests_red_from_the_callers_commit_identity`, baseline 4, target 0. Falsified if one of the named tests is red on a converged seat and green in a plain checkout.

## Impact

- `packages/lagrange_host`: `lagrange-mix`, `lagrange-mix-seat`.
