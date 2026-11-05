## Context

`gatehouse` already knows how to point a checkout at its hooks
(`Gatehouse.Githooks.install/2`) and writes the path relative to the top
level so that each linked worktree resolves its own. What is missing is the
moment it runs: by hand once, and never for a new worktree whose `deps/` is
empty. The plugin already reads the hook input's `cwd` to find the checkout
(`precommit.sh`), so the session hook can find it the same way.

## Decisions

- **The checkout is the `cwd`'s, not the project dir's.** `precommit.sh`
  walks up from `cwd` to `.gatehouse.exs`; the session hook does the same.
  Alternative: `$CLAUDE_PROJECT_DIR`. In a desktop worktree session it names
  the main checkout, which is the failure this change fixes, so it is
  rejected.
- **Prepare, then warn.** The hook runs the three steps and warns only when
  one fails. Alternative: warn only and leave `mix deps.get` to the agent.
  The agent then meets a failing precommit first and reads it as a gate
  failure, so it is rejected.
- **No stamp; the steps are their own no-op.** Every session runs the three
  steps. On a prepared checkout `mix deps.get` finds the lock satisfied,
  `mix compile` finds nothing stale and `mix gatehouse.githooks` rewrites
  the same path. Alternative: a stamp per lock under `_build/`. It saves
  those no-op runs at the cost of a second record of what `deps/` holds;
  it is cut (below).
- **Hooks join `setup`, like the merge driver.** `mix setup` in a fresh
  clone then gives the gates. `gatehouse.githooks` already keeps a foreign
  `core.hooksPath`, so the alias is safe for a product with its own hooks.

## Reuse record

- `Gatehouse.Githooks.install/2` and `mix gatehouse.githooks`.
- The `cwd` walk in `priv/claude_plugin/scripts/precommit.sh`.
- `Igniter.Project.TaskAliases.add_alias/4` as `gatehouse.install` uses it
  for the merge driver.

## Risks / Trade-offs

- **A slow first turn.** `mix deps.get` and `mix compile` in a fresh
  worktree take minutes. Past the hook's timeout the session starts and the
  steps are left to the agent.
- **Offline sessions.** `mix deps.get` fails without a network. The session
  starts, and the context names the checkout and the command.
- **Two hooks on one checkout.** A product hook and the plugin hook both
  run the same steps; the second run is a no-op.
- **The timeout is the hook entry's.** `hooks.json` gives the entry 300
  seconds, and the session starts when it passes. The context then names
  nothing, because the script is stopped before it can write one; the agent
  meets the gap at its first `mix precommit`. A timeout of the script's own
  would name the running step, at the cost of a clock and a process group
  in bash, so it is cut.
- **Every session pays the no-op runs.** Without a stamp, a session on a
  prepared checkout spends `mix deps.get` and a no-op `mix compile` before
  its first turn.

## Cut by the owner's simplification review

The orchestrator, on the owner's simplification review of 2026-11-05, cut
four parts of the first draft. None weakens a check; each removes code that
served no request.

- **`session: [prepare: false]`.** No consumer asked for it, and reading it
  made a bash hook evaluate an Elixir term file. A product that wants no
  preparation disables the plugin's hook.
- **The script's own five-minute limit.** Replaced by the `timeout` field
  of the hook entry, as above.
- **`testing/FR-1003/S3` (a hook path to nothing) and task 2.4 (running
  `mix gatehouse.githooks --check`).** Once the hook runs
  `mix gatehouse.githooks` every session, a hook path that cannot be set
  shows as that step failing, the warning of `testing/FR-1003/S2`'s kind.
- **The lock stamp.** It was not yet written, so it is dropped in favour of
  the steps' own no-op runs.

## Enforcement

The hook is declared in the plugin's `hooks.json`, so every session the
plugin is enabled for runs it; `mix gatehouse.install` writes the alias
through Igniter, so a fresh install cannot miss it. The plugin test runs
the script over a temporary checkout with a fake `mix` on `PATH`.

## Open Questions

None.
