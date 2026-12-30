## Why

Lane `lghookgate-1128` built `coding-loop/FR-1601`: the gate of a turn that can close its task judges the tree with the tick (`lagrange@38145586b:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2082`), so the task commit records the gated tree. Its report (`~/lanes/lghookgate-1128.md`, "Risks, as draft texts" R2) names the one way the two trees can still differ: a gate step that rewrites a tracked file in the worktree.

- The runner takes the check's tree after the gate has run: `run_check/2` calls the gate, then fills `:tree` with `Worktree.snapshot_tree/1` when the check carries none (`lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/runner.ex:1786-1787`). The task commit then stages the whole worktree with `git add -A` (`lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/worktree.ex:265`). A step that formats or regenerates a file during the gate (a formatter, a snapshot or index writer) leaves the worktree on a tree the gate did not judge, and the runner commits it as if it had.
- Today the commit hook catches it by running the whole precommit again on the committed tree (`lagrange@e54eca443:packages/gatehouse/priv/githooks/pre-commit:142`). Once the hook reuses the runner's verdict (`route-the-commit-hooks-gate-and-read-its-verdict-without-mix`, `testing/FR-1610`), nothing catches it.

Open drafts and approved changes checked first: `judge-a-refused-task-commit-by-its-cause` (approved, `coding-loop/FR-827`) records both trees on a refused commit; it changes no gate. `move-a-runs-leftovers-aside-before-restoring-it` and `start-loop-worktrees-from-a-warm-build` name tracked files of a run's restore and seed, not of a gate. The hookdrafts D1 draft (`testing/FR-1603`, lane/hookdrafts-1128) assumes the gated tree is the committed tree and does not check it. None covers a step that rewrites a tracked file.

## What Changes

- **`coding-loop/FR-1646`: a runner gate whose steps change a tracked file is red, naming the file.** The runner snapshots the worktree's tree before it starts the gate and again after; when they differ, the check is red with the finding `gate changed tracked files: PATH...` (at most 10 paths and a count), the gate's own verdict is not reused for the task commit, and the turn's next prompt names the files. A gate whose trees are equal is judged as today.

## Non-Goals

- Which steps may write files; a step that writes only ignored or untracked-and-ignored paths (build output, logs) is not a change of the tree.
- Undoing the step's edit; the coder sees the files and decides.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1646`, beside `coding-loop/FR-1601` and `coding-loop/FR-526`.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: every task gate of every loop run.
  Cost: one more `Worktree.snapshot_tree/1` per gate (a scratch-index `write-tree`, well under a second on the loop's trees).
  Escape hatch: none needed; a gate whose steps write no tracked file sees no change.
- `packages/gatehouse/priv/githooks/pre-commit`: the hook that may then trust the runner's verdict on the committed tree.
  Cost: none; it reads the same verdict.
  Escape hatch: the hook still runs the full gate when no green verdict stands for the staged tree.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Runner task commits whose tree differs from the tree the gate judged | not recorded | 0 |

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (`run_check/2`), `packages/lagrange_loop/lib/lagrange/loop/worktree.ex` (read only).
