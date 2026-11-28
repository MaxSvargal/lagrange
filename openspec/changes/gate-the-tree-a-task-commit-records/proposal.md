## Why

The runner gates a task's tree, then ticks the task and commits a tree the gate never judged. In `checked/7` the gate runs after the preformat (`lagrange@564609240:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2061`), and only `close/6` ticks the task in `tasks.md` (`lagrange@564609240:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2480`) before the task commit. The commit's `pre-commit` hook judges the staged tree (`packages/gatehouse/priv/githooks/pre-commit:142`). It passes at once only on a green `precommit` verdict recorded on that very tree (`packages/gatehouse/lib/gatehouse/commit_gate.ex:31`, the same-tree rule of `testing/FR-1113`). The ticked tree has no verdict, so the hook runs the whole precommit again, locally, on the loop host. The stable-part commit has the same gap: its subtask line is written after its gate (`lagrange@564609240:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2890`).

MEASURED 2026-11-28 by the orchestrator (`mix lagrange.loop log f1664faf`, read-only; translated from the brief): loop f1664faf, task 1.2. The runner's gate was green on tree f1131cfd (event seq 21170, routed to a check seat). Then the commit hook judged tree 8619c183, ran `registries` locally on loop host 130 for 781 s, and refused (seq 21190).

## What Changes

- **`coding-loop/FR-1601`: the runner's gate judges the tree its commit records.** Before the gate of a turn whose closing note closes the task, the runner writes the task's tick, so the gate judges the tree the task commit records. After the gate it puts `tasks.md` back as it was. `close/6` then writes the same tick again, so the committed tree is the gated tree, and the hook passes it on the verdict the gate recorded. A turn that does not close keeps the task open in the worktree and in every kept ref.
- The stable-part commit writes its subtask line before its own gate, and the gate judges that tree.
- No guard changes. The hook still judges every tree that has no green verdict, and a red verdict still refuses. A routed green verdict already reaches the record the hook reads (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:207`, `coding-loop/FR-723/S4`, under `git rev-parse --git-common-dir`). This change adds a scenario that a commit from the loop's linked worktree passes on a verdict recorded there.

## Non-Goals

- Routing the hook's own gate when no verdict exists. That is item (3) of the draft `reuse-the-runners-gate-for-the-tree-a-task-commits` on `lane/hookdrafts-1128`.
- Changing what precommit checks, or the hook's same-tree rule.
- Plan and repair commits. They write nothing after their gate.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1601`.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: every task commit and stable-part commit the loop's runner makes.
  Cost: a missing `Fault-injection:` or `Caught-by:` line under a closing task's tick turns its gate red, one turn earlier than the hook does today.
  Escape hatch: none needed. The tick is the runner's own mechanical edit, and it is undone after the gate.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Runner task commits whose hook runs a precommit (f1664faf 1.2: 781 s on 130) | every task commit | 0 when the runner's gate was green |
| Committed tree equal to the runner's gated tree | never, for a task commit | every task and stable-part commit |

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: `checked/7`, `stable/5`.
- `packages/lagrange_loop/test/lagrange/loop/commit_tree_test.exs`: new.
