## Why

The verdict record (`Gatehouse.Verdicts`, `<git-common-dir>/gatehouse/verdicts.jsonl`, `record-one-verdict-per-tree`) keys a verdict by the staged tree. Some steps also read state outside that tree (an untracked file, a dependency directory, an unstaged edit, the host's load). On 2026-12-09 a red caused by such state stuck to the tree: `Gatehouse.CommitGate` (`packages/gatehouse/lib/gatehouse/commit_gate.ex:37`) found the recorded red for the tree and refused a later commit of the same tree, with the state already fixed, until `mix precommit` ran again by hand.

## What Changes

- **`gates/FR-1593`: a red caused by state outside the tree is not recorded as the tree's verdict.** A step declares whether it reads worktree-only state; when such a step is the cause of a red, the verdict is written with `scope: worktree` and the commit gate ignores it, running the gate again. A red from steps that read the tree alone stands as today.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `gates/FR-1593` (added), beside the verdict-per-tree requirements of `record-one-verdict-per-tree`.

## Non-Goals

- Re-judging a green: a green verdict stays keyed by tree.
- Changing which steps a diff reaches or their cache keys (`key-each-gate-step-on-its-own-inputs`, `rebuild-the-gates-on-one-check-kernel`).

## Metric

- Commits refused on a recorded red whose cause was worktree state: at least 1 on 2026-12-09; target 0.

## Impact

- `packages/gatehouse`: `Gatehouse.Verdicts`, `Gatehouse.CommitGate`, the step metadata of `Gatehouse.Step`.
- Test: `packages/gatehouse/test/gatehouse/verdict_worktree_state_test.exs` (new).
