## Why

Measured on host 178 on 2026-12-25:

- An open item often names nothing its addressee can still do. A lapsed claim opens one item per refresh time (`claim_lapsed:CHANGE:TIME`, `packages/lagrange_loop/lib/lagrange/loop/watch.ex:2210`), an ended run one per loop, a hand-back one per branch and a unit killed by memory one per unit, and none closes before its 48 hour expiry when the change is claimed, run, answered or landed.
- A run resumed by a delivered answer keeps `outcome: failed` in `loops` while its coder works, so its `failed` item stays open and `slot_wait` names a working holder "(not live)".
- The checkout `~/loops/lagrange` was marked bare, and the repair failed on an empty `config.lock` a dead process had left. Reproduced with git 2.43: under a linked worktree's `GIT_DIR`, as a hook has it, every plain `git init` sets `core.bare = true` in the shared config, not only the path-less bare form of `testing/FR-9161`.
- A converge waited for a lane-gate seat at the setup step, with no limit, while the host settings after it stayed unapplied.

## What Changes

- **`coding-loop/FR-12295`: an open item ends with its reason.** One open item per change for a lapsed claim, an ended run and a hand-back, closed once the change is claimed, run, answered, landed or archived. A loop whose answer runs reads as live.
- **`coding-loop/FR-2046`: one `run_ended` item per change**, in place of one per loop.
- **`coding-loop/FR-322`: the kills of one slice within two minutes are one item** naming the slice, its peak, its limit and the units.
- **`deployment/FR-12242`: a stale lock does not stop the repair of a bare checkout**, in the converge and the health collector alike, and `lagrange-mix` drops an inherited `GIT_DIR`.
- **`deployment/FR-12243`: a converge's setup waits for no seat and ends within its limit**, and the host settings that need no build come before it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-12295 (added), coding-loop/FR-2046 (modified).
- `loop-resources`: coding-loop/FR-322 (modified).
- `loop-host`: deployment/FR-12242, deployment/FR-12243 (added).

## Non-Goals

- Moving the row of a resumed loop back to running: its liveness is derived where it is read, and the watch's own count of live loops stays as it is.
- Removing stale locks of a checkout that is not bare.
- Closing a hand-back of an archived change: its unlanded work could still be lost.

## Metric

- Open orchestrator items per kind on 178, before and after the landing.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/`: `inbox.ex`, `watch.ex`, `handbacks.ex`, `reap.ex`, `gc.ex`, `silences.ex`, `failures.ex`, `status.ex`, `health_pass/bare_checkout.ex`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/`: `files/lagrange-unbare` and `files/lagrange-checkout-setup` (new), `files/lagrange-health-units`, `files/lagrange-mix`, `tasks/main.yml`, `tasks/repo.yml`, `tasks/steward_checkout.yml`, `tasks/health.yml`, `defaults/main.yml`.
