## Context

`LaneNew.clone_in/2` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex`) copied the invoking checkout's `deps/` and `_build/` into each lane, and `Lagrange.Loop.Warm.seed_slot/4` hard-linked a seed's `deps/` file by file and copied its dependency builds into each slot. On ext4 without reflink every lane paid the full bytes.

## Decisions

- The cache of a lock is named by the first 16 hex digits of the sha256 of `mix.lock`, the stopgap's scheme, so the session hook can tell a link to its own lock's cache by its name alone.
- One writer per cache through `flock(1)` on `<cache>.lock`, the copy in a scratch directory made read-only and renamed: a reader sees no cache or a whole one, and the kernel drops the lock when a writer dies.
- A `deps/` is shared only when every entry is a dependency `mix.lock` locks: a path dependency placed under `deps/` would make the content depend on more than the lock.
- Dependency builds are hard links, not directory links: Mix deletes a stale beam before it writes the new one, so a recompile stays in the worktree, and each worktree keeps its own `.mix/` manifests, which `clone_in/2` rewrites to its paths. The files are read-only so an in-place write fails instead of reaching other worktrees.
- The build cache key adds the env, the account (hard links to another account's files are refused by `protected_hardlinks`) and the Elixir and OTP versions.
- A worktree's `deps/` is a copy of the cache, never a link (hotfix lgslotdeps-1221, canary loop 8dfc0b30 on 2026-12-21): through a link Mix resolves a path dependency inside a dependency's tree (`deps/lagrange/packages/X` naming `../../packages/Y`) against the cache's real path and the product's own against the worktree, and refuses the mismatch; Phoenix also writes `deps/phoenix/priv` on a fresh compile by another account. `.gatehouse_deps_cache` in the copy names its lock. Path dependencies inside a dependency's tree are left out of the shared builds for the same reason.
- The default root is `<_loop>/deps-cache`, the loop directory a worktree or slot sits in, set-group-ID and group-writable so every pool account reads and registers; never a home directory.

## Risks

- A copy costs the full bytes where the disk takes no reflink; the dependency builds stay shared.
- A `GATEHOUSE_DEPS_CACHE` the pool accounts cannot read leaves each slot to fetch its own.

## Forward review

### Related changes

- `keep-lanes-from-filling-the-disk` (`testing/FR-1057`): its disk floor still applies; this change lowers what each lane writes.
- `prepare-a-worktree-once-per-lock` (`testing/FR-1003`, `testing/FR-1069`): the stamp and the hook stay; the hook skips `deps.get` for a `deps/` copied from the cache of its lock.

### Options

Two-way door: removing the link step brings back the copy; a linked worktree keeps working, and `DepsCache.own/1` turns its link into a copy.

### Load and time budget

One copy of `deps/` and of the dependency builds per lock, env and account; a new worktree of a cached lock writes its project's apps and the dependency manifests only (110.4 MB instead of 300.1 MB on the Lagrange seed).

### Complexity

One module of about 300 lines and small calls at the existing copy, fetch and compile sites.

### Resource bounds

`gc/0` drops each cache no registered worktree links to, after `lane.new` and each seed refresh; it reads one registry directory per cache.

### Recursion and re-entry

`link/2` on a worktree already linked to its lock's cache changes nothing; a second writer of a cache waits on the lock and then finds it made.

### Failure and degraded mode

A cache that cannot be made is a note on stderr and the worktree gets its own copy as before; a dangling `deps/` link is removed by the session hook and fetched again.

### Security and tenancy

Caches are read-only and written only under the lock by the account that makes them; no tenant data is involved.

### Public interface

`Gatehouse.OpenSpec.DepsCache` (`key/1`, `linked?/1`, `link/2`, `own/1`, `link_libs/5`, `gc/0`) and the knob `GATEHOUSE_DEPS_CACHE`.

### Observability

A cache not made is named on stderr; the `<cache>.users/` registry names each worktree that links a cache.

### Second and third step

Share the loop slots' dependency builds once the seed's group-writable files are made read-only; let `launch.sh` drop its copy of `_build/test` into each account's build root.
