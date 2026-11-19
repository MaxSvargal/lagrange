> Superseded in part 2026-11-18 by `record-one-verdict-per-tree`: the pass record becomes the one verdict per tree; the last task (a gate run) still runs.

## Why

A commit under the Claude plugin starts the rest of `mix precommit` in the
background (`testing/FR-1033`), 2 to 5 minutes of machine time, even when the
agent just ran `mix precommit` green on exactly the tree it commits. The
verdict record already keys a verdict by tree and the worker already skips a
tree that holds one, but a `mix precommit` run by hand writes none.

## What Changes

- A green `mix precommit` records a verdict for the tree it checked, in the
  verdict record of `testing/FR-1033`, when the working tree is that tree
  again after the run (`testing/FR-1113`).
- The commit gate's hooks treat that verdict as the commit's own when the
  commit's tree is the recorded tree and no tracked file differs from the
  index, print `precommit: passed on tree <short>`, and run nothing;
  otherwise they run precommit as before.

## Non-Goals

- Changing what `precommit` checks, or which steps the diff reaches.
- Skipping `readonly` and `test_integrity` in the PreToolUse guard.
- Skipping the push gate.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1113`.

## Impact

- `gatehouse`: `Gatehouse.Gates` records the verdict after a green precommit.
- `gatehouse_openspec`: the plugin's `gate-lib.sh`, `background-gate.sh` and
  `gate-worker.sh` share one skip rule.

## Consumers

- Every checkout that installs the gatehouse_openspec plugin: a commit of a
  tree `mix precommit` already passed starts no second run.
