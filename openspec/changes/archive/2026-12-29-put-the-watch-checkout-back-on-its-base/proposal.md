## Why

On 178 the RESHER watch checkout `/home/gate/loops/resher` had its HEAD detached at b8b69aed6 (someone ran `git checkout <sha>`). Every push to main then restarted the watch and recompiled it, about 10 minutes each: the loop store holds 6 `pin:main` items from 2026-12-10 to 2026-12-11, each followed by an exit 75.

`Lagrange.Loop.Pin.advance/4` moves the base through `Git.advance/3`, whose `Git.move/3` runs `update-ref` when HEAD is not on the branch (`packages/lagrange_loop/lib/lagrange/loop/git.ex:229-240`). The ref moves and the working tree, its `mix.lock` with it, stays on the old commit. `why/5` sees "pins Lagrange 3e5c... and the watch runs 23b9...", runs `mix deps.get` in the unmoved tree and exits 75; the restarted watch reads the same old `mix.lock` as its running pin, and the next push does it again. The specs are silent: `coding-loop/FR-319`, `coding-loop/FR-569` and `coding-loop/FR-1940` say the watch "moves the checkout" and never say what a checkout off its base branch is, and nothing stops a restart that changes no pin from repeating.

## What Changes

- **`coding-loop/FR-2258`: the watch checkout is on its base branch before a pin is compared, and a restart that changed nothing does not repeat.**
  - Before `Pin.advance/4` moves or compares, a checkout whose HEAD is not on its local base branch is checked out on it when its tracked files are clean; when they are not, or the checkout fails, the tick holds with the one `pin:<branch>` item naming the checkout, with no `deps.get` and no exit 75.
  - The move onto a commit with another pin checks HEAD, not the branch ref, reached the commit before it runs `deps.get`.
  - A pin restart records its two pins (the checkout's and the running one) in the `pin:<branch>` item. A restart whose two pins equal the recorded ones holds the tick with the item instead of exiting 75; the first settled tick closes the item and the record with it.

## Non-Goals

- Moving a checkout with uncommitted changes, or stashing them.
- A base given as a remote ref (`origin/main`): there is no local branch to check out.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-watch`: adds `coding-loop/FR-2258`, beside `coding-loop/FR-319` and `coding-loop/FR-1940`.

## Metric

| Item | Baseline (178, 2026-12-10 to 12-11) | Target |
|---|---|---|
| Watch restarts per push to main without a pin change, checkout detached | 1 | 0 |
| Repeated pin restarts onto the same two pins | 6 | 0 |

## Impact

- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/pin.ex`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/watch_pin_test.exs`.
