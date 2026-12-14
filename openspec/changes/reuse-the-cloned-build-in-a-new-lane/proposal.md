## Why

`testing/FR-1109` promises that a new lane compiles no dependency again, but
`mix gatehouse.lane.new` in a built product checkout ran a whole compile: on
2026-12-14 a lane of a product (`_build` 1.2G, `deps` 397M) cloned both, then
the session hook's `mix gatehouse.githooks`
(`packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh:192`) ran over 15 minutes at about 310%
CPU, and seven lane starts at once ran seven such compiles on a host at load
65 of 64.

The clone keeps mtimes (`cp -p`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:455`). The cause is Mix's Elixir manifest
(`_build/ENV/lib/APP/.mix/compile.elixir`): it records the directory it was
compiled in, and Mix compiles a project whole again when that directory is
not its current one. Every path dependency and the product itself carried
the source checkout's directory into the lane. `gatehouse.githooks` needs no
compile of its own, but Mix compiles every stale path dependency before it
runs a dependency's task, so it paid for them.

## Evidence

- Fixture (a product with a path dependency of 300 modules, built in test):
  `Gatehouse.OpenSpec.LaneNew.create/3` took 11.4 s and rewrote every
  `.beam` before the change, 3.6 s and rewrote none after it
  (`lane_new_reuse_build_test.exs`, 2026-12-14).
- Elixir 1.20 `Mix.Compilers.Elixir.compile/7`: `old_cwd != File.cwd!()`
  forces a full compile.

## What Changes

- `LaneNew.clone_in/2` rewrites each cloned `compile.elixir` manifest: a
  path equal to or under the source checkout (as given or physical) names
  the lane's physical directory instead; the manifest's mtime is kept. It
  serves both the warm path (`Gatehouse.OpenSpec.Warm.warm/2`) and the cold
  clone.
- `testing/FR-9176` states it.

## Non-Goals

- The session hook's own seed of a bare linked worktree
  (`testing/FR-1507`): it is a shell clone with no Elixir at hand, and a
  lane made by `lane.new` never reaches it. A later change can run the same
  rewrite there.
- Erlang compiler manifests: the hook already drops them on a seed, and a
  path dependency with Erlang sources is not in the evidence.
- Any change to `gatehouse.githooks` itself.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex`,
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/warm.ex` (its
  `physical/1` is shared), and
  `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_reuse_build_test.exs`.
