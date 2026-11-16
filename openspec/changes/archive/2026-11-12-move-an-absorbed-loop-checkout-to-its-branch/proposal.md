## Why

A loop clone held one local commit (a priority line) that later landed on the mirror's branch as a different commit. The converge saw a diverged checkout, kept it, and the watch loop ran code 56 commits old.

## What Changes

- A clean checkout on the row's branch that has diverged from the mirror's branch, where every local commit is already upstream by patch (`git cherry` prints no `+` line), is reset to the mirror's branch with `git reset --keep` as the account, and the loop setup runs again.
- A diverged checkout with any local commit the mirror lacks by patch is kept and named as before.

## Non-Goals

- Resetting a dirty worktree, a checkout on another branch, or a detached `HEAD`.
- Cleaning untracked files.

## Impact

- `packages/lagrange_host`: `priv/ansible/roles/loop_host/tasks/repo.yml`, `test/loop_host_checkouts_test.exs`.
- Capability: `deployment`.

## Consumers

- Operators of loop hosts: a clone whose local work was merged upstream under another commit follows the mirror on the next converge.
  Cost: the local commit objects leave the branch; they stay in the reflog.
  Escape hatch: one local commit the mirror lacks by patch keeps the checkout where it is.
