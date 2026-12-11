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
