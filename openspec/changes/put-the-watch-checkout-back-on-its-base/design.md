## Context

`Lagrange.Loop.Watch.tick/2` calls `Pin.advance(root, base, Git.pending(root, base), opts)` before it reads the base's settings. `Pin.running/2` is the `:pin` option or the root's `mix.lock` read once per BEAM, so a restarted watch takes the working tree's `mix.lock` as its running pin.

## Evidence

- 178, 2026-12-11: `/home/gate/loops/resher` HEAD detached at b8b69aed6; the loop store's items table holds 6 `pin:main` items from 2026-12-10 to 2026-12-11, each followed by an exit 75 (orchestrator brief lgpinwarm-1211).
- `packages/lagrange_loop/lib/lagrange/loop/git.ex:229-240`: `move/3` runs `reset --keep` only when `symbolic-ref HEAD` names the branch, else `update-ref`.
- `packages/lagrange_loop/lib/lagrange/loop/pin.ex:125-150` (origin/main 3e5c412258): `move/5` checks `refs/heads/<base>` reached the commit, not HEAD, then runs `deps.get` and exits 75.

## Decisions

- **D1. Put the checkout back, when that loses nothing.** A clean checkout is checked out on its base branch: what the watch's service expects and what every other tick assumes. A dirty one holds, so nobody's changes are moved or lost. It is a held tick with the existing `pin:<branch>` item, so `Pin.settled/1` closes it on the first tick that passes.
- **D2. Check HEAD after the move.** The restart is only worth it when the working tree's `mix.lock` is the new one.
- **D3. The restart record lives in the item.** The two pins go into the `pin:<branch>` item's data before the exit 75. The restarted BEAM finds them there when the mismatch still stands; a settled tick closes the item and the record goes with it. Nothing new is stored, and nothing else has to be cleared.

## Risks / Trade-offs

- [A person detached the checkout on purpose] -> the watch puts it back only when clean, and the item names the checkout either way.

## Forward review

### Related changes

- `keep-a-loop-checkout-on-its-base` (`deployment/FR-2767`, `coding-loop/FR-2768`): the health pass names a loop checkout off its branch and refuses a commit in a watch's root; this change puts the watch's own checkout back on its base.
- `coding-loop/FR-1940` and `coding-loop/FR-319`: the pin comparison and the settings read run as before, after the checkout is on its base.

### Options

Two-way door: dropping `on_base/2` and `restart/4` from `Pin.advance/4` restores the restart on every mismatch.

### Load and time budget

One `symbolic-ref` per tick on a checkout already on its base; off it, one `status --porcelain` and one `checkout`. A held restart reads the open items once.

### Complexity

Two new private functions in `Pin`; no new state beyond the `pin:<branch>` item's data.

### Resource bounds

One `pin:<branch>` item per base, its data two pins.

### Recursion and re-entry

None: a held tick returns, and the next tick judges again; a restart onto the same pins holds instead of exiting, so no restart loop.

### Failure and degraded mode

A checkout that cannot be put back, dirty or refused by git, holds the tick with the item naming why; the loop starts nothing on that base until a person puts it back.

### Security and tenancy

No new path: the watch runs `git checkout` in its own root as the loop account.

### Public interface

None new: the `pin:<branch>` item's reason and data change.

### Observability

The `pin:<branch>` item names the checkout's HEAD, the base and the reason it holds, and records the two pins of the last restart.

### Second and third step

None planned.
