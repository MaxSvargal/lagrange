## Why

Preparing a checkout is slow, done twice, and done by hand where no session
opens. Three findings of 2026-11-05:

- **Every session runs all three steps, and compiles in the wrong env.**
  `packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh:13`
  runs `mix deps.get`, `mix compile` and `mix gatehouse.githooks` on every
  session start with `MIX_ENV` unset, so it builds `_build/dev`, while
  `mix precommit` runs in `test` (root `mix.exs`, `preferred_envs`). A fresh
  worktree compiles twice. MEASURED 2026-11-05 (the design's Context
  has the host and the conditions): a satisfied `mix deps.get` took 15.6 s, the first test-env compile of a
  worktree with a cloned `_build` took 269.9 s, a no-op one 62.4 s, under
  load. The first compile alone nears the hook's 300 s timeout.
- **The timeout is silent.** When `hooks.json`'s 300 s timeout ends the
  script, the session starts with no context, and the agent meets a failing
  precommit with no word of why.
- **Lane worktrees are prepared by hand.** Agents create lane worktrees
  with `git worktree add` and copy `deps/` and `_build/` from the main
  checkout. No session opens there, so the hook never runs. After a
  dependency bump the copied `deps/` mismatched the lock
  (`ash_oban`, `oban`, `nimble_options`), and the `lagrange_hosting` suite
  failed to start with `elixir_make (Hex package) the dependency is not
  available`: the vendored `packages/vendor/muontrap/mix.exs:22,57`
  compiles with `elixir_make`. Its `extension_test.exs` was then edited
  without being run.

`prepare-the-checkout-a-session-opens` cut a stamp on the ground that the
three steps are their own no-op. The measurements show they are not.

## What Changes

- **The session hook prepares once per lock.** A stamp under `_build/`
  holds the hash of `mix.lock` and the env; a matching stamp skips
  `deps.get` and `compile`.
- **It compiles in `test`**, the env the gates use, and nothing else.
- **It stops waiting at 240 s and says so.** The remaining steps go on in
  the background, logging under `_build/`, and the context names the step
  and the log.
- **Lane preparation brings a worktree's `deps/` to its lock** before a
  package's suite: clone what the main checkout has, then `mix deps.get`,
  under the same stamp.
- **One command makes a lane worktree.** `mix gatehouse.lane.new NAME`
  adds the worktree, clones `deps/` and `_build/`, runs the session hook's
  preparation and installs the githooks.
- **The `lagrange_hosting` suite is run** in a prepared worktree, and
  `extension_test.exs` is fixed if it fails.

## Non-Goals

- Changing `mix precommit`'s own steps.
- Sharing one `deps/` between checkouts. `docs/agents/testing-runs.md`
  already explains why each worktree needs its own `_build`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: modifies `testing/FR-1003`; adds `testing/FR-1045` and `testing/FR-1109`.

## Impact

- `packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh`.
- `ops/lib/lanes.ex` (`prepare/2`).
- `docs/agents/testing-runs.md`: the hand-copy recipe for a lane worktree
  gives way to the gates' preparation.

## Consumers

- axonn, Reelsberry, RESHER: the plugin hook changes. Their sessions
  prepare once per lock and compile in `test`. Cost: none; a product
  whose `precommit` runs in another env keeps compiling twice until it
  names that env. Escape hatch: deleting `_build/gatehouse_prepared`
  forces a full preparation.
