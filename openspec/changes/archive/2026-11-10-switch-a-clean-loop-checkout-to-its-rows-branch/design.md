## Context

`tasks/repo.yml` classifies the checkout in one read-only script and acts in one task as the account.

## Decisions

### D1. The same script classifies a switch

The script prints `switch` when the checkout is on another branch, `git status --porcelain --untracked-files=no` prints nothing, `HEAD` is an ancestor of `refs/remotes/origin/<branch>`, and a local `<branch>` either does not exist or is an ancestor of that ref. The action task runs `git switch -c <branch> --track` when the branch is missing, else `git switch <branch>` and `git merge --ff-only`, so a failure is named by the existing warning and the restart rule of `deployment/FR-284` reads one registered result.

## Enforcement

- `deployment/FR-253/S2`, `S6` and `S7`: `packages/lagrange_host/test/loop_host_checkouts_test.exs`, a real converge over a real mirror and clone.
