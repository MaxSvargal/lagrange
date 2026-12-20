## Why

The owner, 2026-12-20 (translated): "do not copy, reuse the same ones" - one `deps/` per `mix.lock`, used by every worktree, never copied.

`LaneNew.clone_in/2` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:340`) copied `deps/` and `_build/` into every lane (see `## Evidence`). On host 178 (ext4 on one rotating disk, no reflink) every lane and every loop slot gets a full copy of `deps/` and `_build/`, and lane preparation ran `deps.get` and a full compile per launch: a lane took 35 minutes and more to start, and the copies feed the disk saturation (io full 50-70). A hand stopgap in `/home/gate/manual/lanes-1218/launch.sh` links a lane's `deps/` to `~/.cache/lagrange/deps/<repo>-<sha16 of mix.lock>` after `lane.new` copied it.

## Evidence

- MEASURED 2026-12-20 on 178, seed checkout `lgfast-1218` (Lagrange, lock `c5aa1acceb5cee5a`), `du -sb`: `deps/` 85,018,329 bytes, `_build/test` 215,080,588 bytes; one copy of both, 300.1 MB, is what `LaneNew.clone_in/2` wrote per new lane before this change.
- MEASURED same seed: of `_build/test/lib` (162 apps), the project's own apps hold 109,207,245 bytes and the dependency apps 105,866,288 bytes, of which their `.mix/` manifests are 1,165,974 bytes. With this change a lane of the same lock writes 110.4 MB (the project's apps and the dependency manifests), `deps/` 0 bytes (one link): 63% less, and nothing of `deps/` or the dependency builds when the caches exist.
- MEASURED (task, owner): RESHER `deps/` 322 MB and `_build/` 494 MB per lane and slot; lane start 35+ minutes with `deps.get` and a full compile per launch. With the cache of the lock present no `deps.get` runs and no dependency compiles.
- MEASURED 2026-12-20: the stopgap cache under `/home/gate/.cache` (mode 700) cannot be read by the lane accounts (`ls deps/` as dev3bel: Permission denied), so the cache root must be a directory every account reads: `GATEHOUSE_DEPS_CACHE`.
- MEASURED 2026-12-20: Phoenix's compile copies its installer templates into `deps/phoenix/priv` (`File.CopyError ... permission denied` on a read-only `deps/`), so a dependency compiled against the shared cache can fail; the platform compiles a dependency only after making `deps/` the worktree's own.

## What Changes

- **One `deps/` per lock (`testing/FR-12195`, amends `testing/FR-1109`, `testing/FR-1326`, `testing/FR-1339`).** `Gatehouse.OpenSpec.DepsCache`: the cache of a lock is `<GATEHOUSE_DEPS_CACHE>/<first 16 hex digits of sha256(mix.lock)>`, made once under a `flock(1)` of `<cache>.lock` into a scratch directory, made read-only and renamed into place. `LaneNew.clone_in/2` (used by `lane.new`, `Warm.warm/2` and the runner) links the worktree's `deps/` to it, made from the invoking checkout's `deps/` when absent; `lane.new` and `Warm`'s cold preparation publish a `deps/` they fetched by moving it into the cache. A `deps/` holding an entry `mix.lock` does not lock is never shared.
- **Dependency builds shared (`testing/FR-12195`, amends `testing/FR-9177`).** The files of each dependency app of `_build/ENV/lib` are hard links into the build cache of (lock, env, account, Elixir, OTP), made read-only; `.mix/` manifests are copied, links kept; only the project's own apps are copied, so a new worktree's first compile builds only the project.
- **Copy-on-write (`testing/FR-12195`).** `DepsCache.own/1` replaces a link with a writable copy before anything writes `deps/`: the session hook (`testing/FR-1307`) keeps a link to its own lock's cache and skips `deps.get` for it, and clones any other link as before; `Warm`'s cold preparation, a forced dependency compile, the loop's `deps.get` and `Lagrange.Loop.SlotDeps` own first. The cache is never written.
- **Loop slots (`coding-loop/FR-446`).** `Lagrange.Loop.Warm.seed_slot/4` links a slot's `deps/` to the cache of its lock instead of hard-linking the seed's files one by one; the slot's `deps.get` is skipped while the link holds.
- **gc.** Each link registers under `<cache>.users/`; `DepsCache.gc/0`, run after `lane.new` and the loop's seed refresh, drops a cache no registered worktree links to, with its build caches.

## Non-Goals

- The loop slots' `_build/`: a slot's dependency builds stay copied from the warm seed, whose files the pool group writes (`coding-loop/FR-10179`); a hard link would share a writable inode.
- `launch.sh` and its account build roots (`_build/as-USER`, a manual script outside the repository): its stopgap block becomes a no-op once `deps/` is a link.
- Caches the stopgap made (`<repo>-<sha16>`, no `.users`): kept, never collected.

## Consumers

- Every lane `mix gatehouse.lane.new` makes, every loop slot `Lagrange.Loop.Warm.seed_slot/4` seeds, and the session hook of each agent session in them.

## Capabilities

### Modified Capabilities

- `testing`: `testing/FR-12195` added.
- `gates`: `testing/FR-1109` modified.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/deps_cache.ex` (new), `lane_new.ex`, `warm.ex`, `priv/claude_plugin/scripts/session-start.sh`.
- `packages/gatehouse/lib/gatehouse/config.ex`: the knob `GATEHOUSE_DEPS_CACHE`.
- `packages/lagrange_loop/lib/lagrange/loop/warm.ex`, `worktree.ex`, `slot_deps.ex`.
