## Why

The owner reported on 2026-11-25 that the `main` of their own machine, where they had merged branches, failed its pre-push on requirement ids and on citations. Ids are reserved when a draft is written (`mix gatehouse.openspec.id_next`, `verification/FR-1105`, `FR-1158`) and renumbered at a lane's trial merge (`verification/FR-1031`), and the citations are checked per draft, but nothing runs either check when a person merges branches into a trunk by hand: gatehouse ships `pre-commit`, `commit-msg` and `pre-push` hooks (`packages/gatehouse/priv/githooks`), and git runs `pre-commit` for no merge commit. The first check after such a merge is the pre-push, which judges the whole pushed range (`packages/gatehouse/priv/githooks/pre-push:33`).

## What Changes

- gatehouse ships a `pre-merge-commit` hook (`gates/FR-084`). On a merge into the product's base branch that the person runs in a checkout with the hooks installed, it runs `mix gatehouse.openspec.ids`, the `unreserved ids` check, and the `citations` check of the changes the merge brings, on the merged tree, and refuses the merge with their findings and fixes. It starts no other check and takes at most 60 s; past that it prints the command to run and lets the merge through.
- The orchestrator skill's section on merging by hand, and the owner's local steps, name the same commands.

## Non-Goals

- Installing hooks: `install-git-hooks-from-gatehouse-only` owns the installer, and a checkout without it runs no hook.
- Renumbering: `verification/FR-1382` renumbers on demand.
- The pre-push check: unchanged.

## Metric

- Pre-push reds on ids or citations in a trunk that a person merged: 1 reported by the owner on 2026-11-25, not found in any log on 130. Target 0. A person counts them, since no host log holds a local main's push.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `gates/FR-084` added.

## Impact

- `packages/gatehouse/priv/githooks/pre-merge-commit`, `packages/gatehouse/lib/gatehouse/githooks.ex`.
