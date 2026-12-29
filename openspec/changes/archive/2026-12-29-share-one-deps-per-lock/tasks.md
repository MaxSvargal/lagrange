## 1. One deps/ per lock (`testing/FR-12195`, `testing/FR-1109`, `testing/FR-1326`, `testing/FR-1339`)

- [x] 1.1 `Gatehouse.OpenSpec.DepsCache`: `key/1`, `link/2` (made once under `flock(1)`, scratch directory renamed into place, read-only, only from a `deps/` the lock accounts for), `linked?/1`, `own/1`, registration under `<cache>.users/` and `gc/0`; the knob `GATEHOUSE_DEPS_CACHE`. {tokens: 30000} {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/deps_cache.ex -- the cache maker renames the scratch directory without `chmod -R a-w`.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/deps_cache_test.exs -- `testing/FR-12195/S1` (a write to the cache is no longer refused).
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH=../../deps mix test test/gatehouse/open_spec/deps_cache_test.exs` green (5 tests, 178, 2026-12-20).
- [x] 1.2 `LaneNew.clone_in/2` links `deps/` when the checkout's lock equals the worktree's, else copies as before; `lane.new` publishes a fetched `deps/` and runs `gc/0`; `Warm`'s cold preparation links to an existing cache or owns before `deps.get` and publishes after; `Warm.warm?/1` accepts a linked `deps/`; a forced dependency compile owns `deps/` first. {tokens: 20000} {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/deps_cache.ex -- `link_libs/5` copies each app with `File.cp_r!/2` instead of hard links.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/deps_cache_test.exs -- `testing/FR-12195/S5` (the dependency beam is not the build cache's inode).
  Verify: as 1.1, and `lane_new_reuse_build_test.exs`, `lane_new_warm_test.exs`, `warm_worktree_test.exs`, `warm_current_source_test.exs`, `lane_new_node_modules_test.exs`, `lane_new_ready_test.exs`, `test/lane_new_test.exs` green but the one `lane_new_test.exs` case git refuses for "dubious ownership" as another account.
- [x] 1.3 The session hook keeps a `deps/` linked to its own lock's cache and skips `deps.get` for it; any other link is cloned as `testing/FR-1307` says. {no-behavior: a shell guard the scenarios of 1.1 do not reach; checked with `bash -n`} {tokens: 5000} {tier: standard}
  Replaced by 5.1: a linked `deps/` always becomes a copy, and a copy marked with its own lock's cache skips `deps.get`.

## 2. Dependency builds shared (`testing/FR-12195`, `testing/FR-9177`)

- [x] 2.1 `DepsCache.link_libs/5`: the files of each dependency app of `_build/ENV/lib` are hard links into the build cache of (lock, env, account, Elixir, OTP), read-only, `.mix/` copied and links kept; `clone_in/2` copies only the project's own apps when `deps/` is linked. {tokens: 15000} {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/deps_cache.ex -- as 1.2.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/deps_cache_test.exs -- `testing/FR-12195/S5`.
  Verify: as 1.1.

## 3. Loop slots (`coding-loop/FR-446`)

- [x] 3.1 `Lagrange.Loop.Warm.seed_slot/4` links a slot's `deps/` to the cache of its lock (the scratch checkout keeps its copy); `Worktree`'s `deps.get` is skipped while the link holds and owns `deps/` first otherwise; `SlotDeps` owns before it moves a dependency; the seed refresh runs `gc/0`. {tokens: 15000} {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/warm.ex -- `seed_deps/4` always hard-links the seed's files.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/warm_seed_test.exs -- to run on a seat: two seat runs on 2026-12-20 stopped compiling `yamerl` in seat 6's own `deps/` before any test.
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/warm_seed_test.exs,...slot_deps_owner_test.exs,...worktree_test.exs` green.

## 4. Measurement and gates

- [x] 4.1 Measure a lane's start time and bytes written with the cache present, as gate, from `launch.sh`, and add the MEASURED rows to the proposal. {tokens: 5000} {tier: deep} {no-behavior: moved to verify-finished-changes-on-their-hosts}
- [x] 4.2 {no-behavior: gate runs; no logic} `openspec validate share-one-deps-per-lock --strict`, `mix openspec.check` and the landing batch's precommit. {tokens: 5000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.

## 5. Hotfix: slots that cannot read or compile the cache (lgslotdeps-1221)

- [x] 5.1 `DepsCache.root/1` defaults to `<_loop>/deps-cache` (group-shared, set-group-ID, cache files readable by every account; `GATEHOUSE_DEPS_CACHE` overrides; none outside a loop), and `link/2` gives each worktree and slot a writable copy of the cache (`.gatehouse_deps_cache` names its lock, `cached?/1` reads it) instead of a link, so path dependencies inside `deps/` resolve in the worktree; `gc/1` keeps a cache a worktree holds a copy of; `clone_in/2` copies path dependencies inside a dependency's tree; the session hook skips `deps.get` for a copied `deps/` and clones any link. {tokens: 20000} {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/deps_cache.ex -- `link/2` replaces `deps/` by a symlink to the cache again.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/deps_cache_test.exs -- `testing/FR-12195/S6` (`mix compile` in the slot: "the dependency lagrange_test_kit in mix.exs is overriding a child dependency ... deps-cache/<key>/lagrange/packages/lagrange_resource/mix.exs").
  Verify: `cd packages/gatehouse_openspec && MIX_ENV=test MIX_DEPS_PATH=$PWD/../../deps mix test test/gatehouse/open_spec/deps_cache_test.exs test/gatehouse/open_spec/lane_new_reuse_build_test.exs test/gatehouse/open_spec/lane_new_warm_test.exs test/gatehouse/open_spec/warm_worktree_test.exs test/gatehouse/open_spec/warm_current_source_test.exs test/claude_plugin_session_start_test.exs` green (46 tests, 178, 2026-12-20).
