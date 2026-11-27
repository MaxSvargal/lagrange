## Why

On 2026-11-19 the dev server's Lagrange watch (`lagrange-loop-lagrange`, checkout `~/loops/lagrange`) moved its checkout from 3ee1828ea to 42aed60ee. Commit 3ee1828ea raised swoosh to 1.30 and changed `mix.lock` (finch, swoosh, idna, nimble_pool). The watch ran no `mix deps.get`, and each restart of its service then died with "the dependency is out of date ... Can't continue due to errors on dependencies". The watch stalled for about an hour, until the orchestrator ran `deps.get` by hand.

`Lagrange.Loop.Pin.advance/4` (`packages/lagrange_loop/lib/lagrange/loop/pin.ex:58`) runs `deps.get` and restarts only when the `lagrange` git pin in `mix.lock` changes (`coding-loop/FR-319`). A product's own hex bump, or any change to Lagrange's own checkout (whose lock pins no Lagrange), moves the lock through the plain fast-forward of `Lagrange.Loop.Git.advance/3` (`packages/lagrange_loop/lib/lagrange/loop/git.ex:159`) without a fetch.

## What Changes

- Before the watch moves its checkout, it also compares the new commit's `mix.lock` with the one at its current commit. When they differ and the pin does not, it moves the checkout, runs `mix deps.get` and exits 75, the restart path of `coding-loop/FR-319`.
- A routine lock change opens no inbox item. A failed `deps.get` moves the checkout back, holds the tick and keeps one `pin:<branch>` item with the command's last lines, as a failed pin fetch does.
- A move that leaves `mix.lock` alone runs no fetch and no restart.

## Consumers

- Lagrange's own watch on the dev server (`lagrange-loop-lagrange`, `packages/lagrange_loop/lib/lagrange/loop/watch.ex`), whose lock pins no Lagrange: every dependency bump on its `main`.
- RESHER, Axonn and Reelsberry watches: their own hex bumps, beside the pin changes `coding-loop/FR-319` already covers.

Cost: one `git show` of the current `mix.lock` on a tick that moves the checkout, and a `deps.get` and restart when the lock changed.
Escape hatch: none needed; a failed fetch holds the old commit with one item, as a failed pin fetch does.

## Non-Goals

- Repairing a checkout whose dependencies are already stale before this change is deployed. Its next lock change, or a person's `mix deps.get`, brings it in line.
- Fetching for slots or worktrees: the warm seed already keys on `mix.lock` (`coding-loop/FR-448`).

## Impact

- `lagrange_loop`: `Lagrange.Loop.Pin` (`packages/lagrange_loop/lib/lagrange/loop/pin.ex`).
- Capability: `loop-watch` (`coding-loop/FR-569` added).

## Evidence

- `packages/lagrange_loop/lib/lagrange/loop/pin.ex`: `advance/4` takes the fetch path only when `of/1` of the new lock differs from `running/2`.
- `packages/lagrange_loop/lib/lagrange/loop/git.ex`: `fast_forward/4` moves the checkout without touching dependencies.
