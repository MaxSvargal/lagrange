## Why

On 2026-12-30 on host 178 the steward landed three lanes as one batch and the landing stopped at `deps: red`: `Updating ash_sdui ... fatal: reference is not a tree`. Only lane rs291a-1230 raised `ash_sdui`, yet rs140c-1229 and rsweb-1230, whose lock is main's, were refused with it: a red that names no branch was given to every branch of the batch (`packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex:409`).

The commit was on the host's mirror `/srv/git/ash_sdui.git`. The loop accounts read the mirror rewrites of `/etc/lagrange-loop.gitconfig` (`deployment/FR-302`); the steward's account did not include them, so its `deps.get` went to the public forge, which does not hold the commit.

## What Changes

- **`coding-loop/FR-12464`**: a red of several lanes that names none of them refuses none; each following pass lands half as many until the culprit lands alone.
- **`deployment/FR-12309`**: the steward's account includes the mirror rewrites as each loop account does.

The halves are landed by later passes, not within the pass that went red. One landing may take 40 minutes (the landing's deadline) of the 45 the steward's unit gives a pass, so halves would rarely fit, and a second path for those that do would be more code. The pass writes how many lanes the next one takes to `landing-split-REPO` in the lane reports directory. A batch of four with one culprit is resolved in at most five landings, one per pass.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-12464`.
- `deployment`: ADDED `deployment/FR-12309`.

## Non-Goals

- A landing that names the red lane: its output stays as it is, and a red that names a branch is treated as before.
- Rewrites for accounts other than the loop accounts and the steward's.

## Metric

| Item | Baseline (MEASURED 2026-12-30) | Target |
|---|---|---|
| Lanes refused with a batch another lane turned red, one landing of three | 2 | 0 |

## Impact

- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex`.
- `lagrange_host`: `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward.yml`, `git_insteadof.yml` and the new `git_insteadof_include.yml` of the same directory.
