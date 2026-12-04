## Why

The lanes that built the push guard (`stop-a-push-that-breaks-a-product`)
and the once-per-lock worktree preparation (`prepare-a-worktree-once-per-lock`)
left eight gaps, each checked against `main` at ebcf892d on 2026-11-05:

- **A cached canary pass outlives the base it was measured on.** The
  `canary` step's cache key is `Ops.Canary.stamp/1` (`ops/lib/gates.ex:255`),
  which holds only the products' remote heads. After `origin/main` moves,
  the range the removed-package check reads changes, and the cached pass
  is still served.
- **Which product `mix.exs` files count is a path heuristic.**
  `Ops.Canary.named_deps/1` (`ops/lib/canary.ex:407-418`) skips any path
  segment `deps`, `priv` or starting with `test`. An umbrella app named
  `apps/testkit` is skipped; a fixture project under `fixtures/` is read.
- **Each product is fetched twice per push.** `removed/2` fetches it
  (`ops/lib/canary.ex:243`) and the build report fetches it again
  (`ops/lib/canary.ex:70`).
- **"Changed package" ignores `config/` and declared files.**
  `shipped?/2` (`ops/lib/canary.ex:300-301`) counts only `lib/`, `priv/`
  and `mix.exs`, so a range that changes a package's `config/` or an asset
  its `package: [files:]` ships names no missing Breaking entry.
- **The session hook's background steps survive only by ignoring HUP.**
  `session-start.sh:181` runs them under `trap '' HUP` in the hook's
  process group, with no new session, so a signal to the group kills them
  and the stamp is never written.
- **A worktree with no `deps/` needs a manual `mix deps.get` first.**
  `Ops.Lanes.prepare/2` calls `prepare_deps/1` (`ops/lib/lanes.ex:31`)
  from a Mix task, which loads the root project, which needs `deps/`.
- **The stamp claims more than was done.** `prepare_deps/3` writes the
  `testing/FR-1003` stamp after `mix deps.get` alone
  (`ops/lib/lanes.ex:65-66`); the hook then reads it as "deps, compile
  and githooks done" and skips `mix compile`.
- **`ops` calls a module it does not depend on.** `Ops.Lanes.db_connections/0`
  (`ops/lib/lanes.ex:343`) calls `LagrangeTestKit.Database.max_connections/0`,
  and `ops/mix.exs` does not list `lagrange_test_kit`, so the compile
  warns that the function is undefined whenever the test kit compiles
  after `ops`.

## What Changes

- The canary's cache key holds the range's base and head commits as well
  as the products' heads.
- The canary reads a product's own Mix projects: its root `mix.exs` and,
  for an umbrella, each `mix.exs` under its `apps_path`. No path
  heuristic.
- One fetch per product per gate run, shared by the removed-package check
  and the build report.
- A package changed when the range touches a file it ships: its
  `package: [files:]` list when it declares one, else `lib/`, `priv/`,
  `config/` and `mix.exs`.
- The hook's background steps run in a session of their own.
- A linked worktree with no `deps/` is prepared by the gate run that
  needs it, without loading the root project first.
- The stamp names the steps it covers, and a reader skips only those.
- `ops` reaches the test kit's connection count without a compile-time
  call into a package it does not depend on.

## Non-Goals

- Making the canary's build result block a push (`testing/FR-295` keeps
  it a report).
- Changing which products the canary file lists.
- Sharing `_build/` between worktrees; only `deps/` is seeded.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1063` to `testing/FR-1069`.

## Impact

- `ops`, the app lagrange_ops, whose suite holds the tests of
  `testing/FR-1040` to `FR-1043` and `FR-1045`: `Ops.Canary`,
  `Ops.Gates` (the canary step's inputs), `Ops.Lanes`, `ops/mix.exs`.
- The app gatehouse_openspec, whose suite holds the tests of
  `testing/FR-1044` and `FR-1046`:
  `packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh`.

## Consumers

- Axonn, Reelsberry, RESHER: no edit. The canary reads their projects as
  Mix does, so a test-named umbrella app is no longer skipped. Cost: none.
- A person opening a session in a fresh worktree: the first gate run
  prepares it instead of failing. Cost: none.
