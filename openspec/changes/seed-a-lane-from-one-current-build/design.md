## Context

A warm lane copies a lock-equal sibling's `_build` and `deps` (`testing/FR-1326`) and rebases its manifests (`testing/FR-9176`). Mix compiles a dependency again when its `.mix/compile.elixir_scm` is missing, which `Gatehouse.StaleDependents` removes from stale dependents. On 178 the source checkout's test build had 12 of 152 such manifests, so each lane paid a full dependency compile in its session hook.

## Decisions

- Bring the source current, not each lane: `mix deps.loadpaths` in the source under Mix's own build lock. Concurrent lanes queue on that lock, and the ones after the first find nothing stale (`deps.loadpaths` checks the deps again inside the lock).
- Bound it with `Gatehouse.Child`'s hang bound (a wait with no output and no CPU) instead of a fixed deadline: a real compile prints and burns CPU, a stuck waiter does neither.
- On failure, seed as before and say so with the holder's pid. A lane is never refused for a stale source.
- Skip `_build/as-*` in `clone_in/2`, the one copy path of warm, cold clone, land seed and loop runner.
- In the agent CLI, treat a foreign path in the account's root like a missing seed: copy again.

## Forward review

### Related changes

- reuse-the-cloned-build-in-a-new-lane (`testing/FR-9176`) rebases the cloned manifests; this change keeps that path and runs before it.
- lgagentstart-1215 (start-every-agent-turn-ready-to-work) rewrites links in the same `as_user` seed; this change adds one test beside it and one stderr line.

### Options

Two-way door: a call before the copy, a filter in one copy function, one more condition in a shell test. Each reverts alone.

### Load and time budget

One glob of `_build/test/lib/*/.mix` per warm lane. One `mix deps.loadpaths` in the source while it is stale: on 178 that is one full dependency compile, once, instead of one per lane (lane `hook_s` was 1400 to 3400 s). Each copy on 178 is about 1.2 GB smaller. The `as_user` check is one `find` of the account's root per env per turn, stopping at the first foreign path.

### Complexity

O(apps) for the stale test, O(entries of `_build`) for the filter, O(files of the account's root) for the ownership test.

### Resource bounds

No new state. The compile writes only into the source's existing `_build/test`.

### Recursion and re-entry

`deps.loadpaths` is idempotent; a second lane finds nothing stale and runs no mix. The `as_user` copy is the existing seed and is made again only while a foreign path or a stale seed remains.

### Failure and degraded mode

A `deps.loadpaths` that fails or hangs ends at the hang bound (default from the root's heavy-run config, else 30 minutes); the lane is seeded as before and a stderr note names the lock holder. A foreign path the copy cannot replace is named on stderr; Mix still fails on it, as today, but the cause is now in the turn's output.

### Security and tenancy

No new grant. Leaving out `as-*` stops one account's files from landing in another account's lane.

### Public interface

`Gatehouse.OpenSpec.Warm.outdated/1` is new; `warm/2` takes the existing `hang_ms:` of `Gatehouse.Child`. Compatible.

### Observability

The stderr note of `lane.new` names a source that could not be brought current and the lock holder; the existing `lane_setup` row's `hook_s` should fall.

### Second and third step

The `session-start.sh` shell clone (`FR-1507`) and the loop's `launch.sh` seeding of `as-ACCOUNT` still copy account roots; a later change moves them onto `clone_in/2`.

### Grounding

`packages/gatehouse_openspec/lib/gatehouse/open_spec/warm.ex:113-130`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:320-345`,
`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:50-76`,
`packages/gatehouse/lib/gatehouse/stale_dependents.ex`.
