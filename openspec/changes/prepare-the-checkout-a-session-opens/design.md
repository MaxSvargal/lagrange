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
  failure, so it is rejected as the default and kept as `prepare: false`.
- **One stamp per lock per checkout.** The stamp is
  `_build/.gatehouse-session-<first 16 hex of the lock's sha256>`. A changed
  lock prepares again; an unchanged one costs a file test.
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
  worktree take minutes. The hook has a timeout; past it the session starts
  with a warning and the steps are left to the agent.
- **Offline sessions.** `mix deps.get` fails without a network. The session
  starts, and the context names the missing deps and the command.
- **Two hooks on one checkout.** A product hook and the plugin hook both
  run. They do the same steps under the same stamp, so the second does
  nothing; a product with a different stamp runs `deps.get` twice, which is
  idempotent.

## Open Questions

- Should the hook also run `mix gatehouse.githooks --check` and put its
  finding in the context, once `stop-the-gates-reporting-green` lands?
- Is the timeout a setting, or one fixed value for all products?
