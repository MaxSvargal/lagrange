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
not its current one. Every path dependency under `deps/` (the kit's packages)
and the product itself carried the source checkout's directory into the lane. `gatehouse.githooks` needs no
compile of its own, but Mix compiles every stale path dependency before it
runs a dependency's task, so it paid for them.

## Evidence

- Fixture (a product with a path dependency of 300 modules, built in test):
  `Gatehouse.OpenSpec.LaneNew.create/3` took 9.3 s and rewrote every
  `.beam` of the dependency before the change, 4.7 s and rewrote none
  after it (one run each on a lane-gate seat at host load about 150,
  `lane_new_reuse_build_test.exs`, 2026-12-14).
- Elixir 1.20 `Mix.Compilers.Elixir.compile/7`: `old_cwd != File.cwd!()`
  forces a full compile.

## What Changes

- `LaneNew.clone_in/2` rewrites each cloned `compile.elixir` manifest: a
  path under the source checkout's `deps/` (as given or physical) names
  the lane's physical `deps/` instead; the manifest's mtime is kept. The
  checkout's own code and its in-repository path dependencies compile
  again in the lane: a module holds the absolute `__DIR__` it was compiled
  with (about 40 module attributes of the kit read files by it), so a
  moved manifest would let the lane's code read the checkout's files. It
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
- Any change to `gatehouse.githooks` itself: with the dependencies' build
  reused it compiles nothing.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex`,
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/warm.ex` (its
  `physical/1` is shared), `packages/gatehouse_openspec/.sobelow-skips.tsv`
  (the manifest read, as `packages/gatehouse/.sobelow-skips.tsv` records
  its own build files), and
  `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_reuse_build_test.exs`.
