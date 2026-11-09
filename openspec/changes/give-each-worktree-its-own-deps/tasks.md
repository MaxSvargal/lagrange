## 1. A worktree's own deps

- [ ] 1.1 Confirm `mix gatehouse.lane.new` clones a linked `deps/`. Verify: `packages/gatehouse_openspec/test/lane_new_test.exs` "lanes on two locks made from a checkout whose deps is a link get two deps of their own" passes; it makes two lanes on two locks from a checkout whose `deps` links to a shared directory, and asserts each lane's `deps` is a directory holding its own lock's fetch and the shared one holds none. Oracle: on `main` the lanes' `deps` are links.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex -- `cp` without `-H` (the code on `main`)
  Caught-by: packages/gatehouse_openspec/test/lane_new_test.exs -- "lanes on two locks made from a checkout whose deps is a link get two deps of their own"
- [ ] 1.2 Confirm the session hook replaces a linked `deps/` and drops the stamp. Verify: `packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs` "a worktree whose deps links to a shared directory is prepared in a clone of its own" passes; with a matching stamp, `deps` becomes a directory holding the shared contents and the stub's fetch, and the shared directory is unchanged.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh -- kept the stamp when replacing the link, so only `gatehouse.githooks` ran
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs -- "a worktree whose deps links to a shared directory is prepared in a clone of its own"
- [ ] 1.3 Confirm `Ops.Lanes.prepare_deps/3` fetches into the worktree's own `deps/`. Verify: `ops/test/seed_builds_test.exs` "a worktree whose deps links to the main checkout's fetches into a clone of its own" passes; the main checkout's `oban` stays at 2.19.0 while the worktree's reaches 2.20.1.
  Fault-injection: ops/lib/lanes.ex -- `File.dir?/1` in place of `own_dir?/1` and no removal of the link (the code on `main`)
  Caught-by: ops/test/seed_builds_test.exs -- "a worktree whose deps links to the main checkout's fetches into a clone of its own"

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate give-each-worktree-its-own-deps --strict`. Verify: each exits 0. {no-behavior: gate runs; no logic}
