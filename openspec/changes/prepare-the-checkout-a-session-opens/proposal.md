## Why

A product that adopts `gatehouse` gets its gates on commit only if two
things hold in the checkout an agent works in: `deps/` holds the lock's
dependencies, and git's `core.hooksPath` points at a hooks directory that
exists there. Neither is set up for it today.

- **Hooks are opt-in by hand.** `mix gatehouse.install` adds
  `gatehouse.merge_driver` to the `setup` alias (`gatehouse.install.ex:50`)
  but not `gatehouse.githooks`. A product that never runs it by hand has no
  `pre-push` gate at all.
- **A linked worktree can have no hooks and no gate.** `Gatehouse.Githooks`
  writes the hook path relative to the top level, "so each linked worktree
  resolves it to its own" (`githooks.ex`). A fresh worktree has an empty
  `deps/`, so that path names a directory that does not exist and git runs
  no hook, silently. The plugin's `precommit.sh` then runs `mix precommit`
  in that worktree and fails on missing deps, which reads as a gate failure
  rather than a setup gap.
- **A product's own session hook prepares the wrong checkout.** RESHER's
  `SessionStart` hook prepares the tree named by `$CLAUDE_PROJECT_DIR`. In a
  desktop worktree session that is the main checkout: the stamp it writes
  sits in the main checkout's `_build/`, and the worktree keeps an empty
  `deps/` (observed in RESHER, 2026-11-04). Each product writing this hook
  again repeats the mistake.

RESHER's owner approved both on 2026-11-04 (its change 151, task 7.4) and
asked that the platform do it, not each product.

Depends on: `stop-the-gates-reporting-green`, for `gatehouse.githooks --check`.

## What Changes

- `mix gatehouse.install` adds `gatehouse.githooks` to the `setup` alias
  and runs it, as it does for `gatehouse.merge_driver`. A `core.hooksPath`
  outside any gatehouse is still kept.
- The `gatehouse-openspec` plugin gets a `SessionStart` hook. It finds the
  checkout from the hook input's `cwd` (the nearest directory holding
  `.gatehouse.exs`), not from `$CLAUDE_PROJECT_DIR`.
- When that checkout's `_build/.gatehouse-session-<lock hash>` stamp is
  missing, the hook runs `mix deps.get`, `mix compile` and
  `mix gatehouse.githooks` there, then writes the stamp. A second session on
  the same lock does nothing.
- When a step fails or times out, the session still starts, and the hook's
  context names the checkout, the failed command and what is missing.
- When the checkout's hook path resolves to a directory that does not exist,
  the context says git runs no hooks in that checkout.
- `session: [prepare: false]` in `.gatehouse.exs` keeps only the warnings.

## Non-Goals

- Preparing anything beyond deps, build and hooks: no database, no assets,
  no product tasks. A product adds those to its own `setup` alias.
- Replacing a product's own `SessionStart` hook. A product may keep one; the
  stamp lets both run without doing the work twice when they agree on it.
- Running hooks for a checkout without a `.gatehouse.exs`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1002` (install points the hooks) and
  `testing/FR-1003` (a session prepares the checkout it opens in).

## Impact

- `packages/gatehouse`: `mix gatehouse.install`.
- `packages/gatehouse_openspec`: `priv/claude_plugin/hooks/hooks.json`, a new
  `priv/claude_plugin/scripts/session-start.sh`, the `session:` setting.
- Products: a session in a fresh worktree spends one `mix deps.get` and
  `mix compile` before its first turn.

## Consumers

- RESHER: drops the deps and stamp part of `.claude/hooks/session_start.sh`
  and keeps its own `usage_rules.sync` step (its change 151, task 7.4).
  Cost: one alias line from `gatehouse.install`.
  Escape hatch: `session: [prepare: false]`.
- axonn, Reelsberry.
  Cost: the first session in a fresh worktree waits for deps.
  Escape hatch: `session: [prepare: false]`.
