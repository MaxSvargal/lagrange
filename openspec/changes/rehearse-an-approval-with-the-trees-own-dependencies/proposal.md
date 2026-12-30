## Why

A rehearsal of an approval in a clone of a product fails at its last step: the commit hook of the throwaway clone says that a dependency is not locked, while the same commit passes in the checkout. The clone holds `deps` as a link. A dependency with a path dependency of its own resolves that link, so `mix` sees two paths for one package. `Gatehouse.Clone.with_checkout/2` already gives its commands the real directory, but the approval started `git commit` without that environment (`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:570`), and the commit gate handed its shadow worktree the link (`packages/gatehouse/lib/gatehouse/commit_gate.ex:278`).

## What Changes

- **`verification/FR-9172`**: the hooks of the rehearsal read the dependencies of the tree, not the link the clone holds. The approval gives its `git` commands the environment of the clone, and the commit gate resolves `deps` before it names it to the shadow worktree.

## Non-Goals

- How the clone is made, and which hooks it runs.
- The dependencies of a commit in a checkout whose `deps` is a directory: they stay as they are.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: MODIFIED `verification/FR-9172`.

## Impact

- `gatehouse_openspec`: `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex`.
- `gatehouse`: `packages/gatehouse/lib/gatehouse/commit_gate.ex`.

## Consumers

- Every product that rehearses an approval, most of all one that takes the platform as a git dependency.
  Cost: none, a rehearsal runs the same commands.
  Escape hatch: approve without the rehearsal, as before.

## Metric

| Item | Baseline (the fixture of S5, 2026-12-30) | Target |
|---|---|---|
| Rehearsals refused for the clone's own dependencies | every one | 0 |
