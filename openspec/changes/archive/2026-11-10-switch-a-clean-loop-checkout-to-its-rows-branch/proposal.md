## Why

When inventory changes a repository row's `branch` (develop to main), the converge only warned that the checkout was on another branch, and the loop kept running the old branch until an operator ran `git switch` on the server.

## What Changes

- A checkout on another branch whose tracked files are unchanged and whose `HEAD` is an ancestor of the mirror's row branch is switched to that branch, created tracking the mirror when missing, and fast-forwarded, as the account.
- A checkout with a modified tracked file, or whose `HEAD` is not an ancestor of the mirror's branch, or whose local branch of that name is not an ancestor of the mirror's, is kept and named as before.
- A running loop unit restarts after the switch, as after a fast-forward (`deployment/FR-284`).

## Non-Goals

- Switching a detached `HEAD`.
- Discarding or stashing local work to make a switch possible.

## Impact

- `packages/lagrange_host`: `priv/ansible/roles/loop_host/tasks/repo.yml`, `test/loop_host_checkouts_test.exs`.
- Capability: `deployment`.

## Consumers

- Operators of loop hosts: a branch change in inventory takes effect on the next converge.
  Cost: a checkout left on an old branch with nothing local is moved without asking.
  Escape hatch: a local commit or a modified tracked file keeps the checkout where it is.
