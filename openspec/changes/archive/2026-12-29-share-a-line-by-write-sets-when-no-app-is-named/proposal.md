## Why

The owner, 2026-12-13: "the loop must start tasks in large batches, also from different changes, not one by one".

A task of another change joins a coder session's batch only when both changes run in one line (`coding-loop/FR-051`), and the watch puts changes in one line only by the Jaccard index of the app sets their contracts' scenarios name (`coding-loop/FR-349`). `coding-loop/FR-349` also says: "A change whose contract names no app SHALL run in a line of its own." A single-app product names no app (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1283`): on RESHER's main (`e9c02a909`), none of the 173 approved changes with open tasks has an `app:` in its `contract.yaml` scenarios. So every RESHER change runs alone, and no session can take a task of a second change. On 178 (2026-12-11 to 13), 0 of 402 RESHER loops held more than one change. The spec forbids what the owner asked for on such a product.

The owner, 2026-12-13: "the calculation must be built from the expected context window of 200k to 250k tokens per agent". Inside one change, `coding-loop/FR-051` also ends a batch when the next task's write set neither overlaps the batch's nor reaches `batch_affinity` (`coding-loop/FR-347`), and at `batch_tasks` (6), while budget is left (`coding-loop/FR-052`). A replay of the runner's decision over RESHER's 173 startable changes (40000-token session prefix, 80000 per task without `{tokens:}`, session sizes as fixed in `Lagrange.Loop.Batch.size/3`) gives 1.67 tasks and a mean peak of 174000 per session, with 1011 rotations by the join test. Batching by budget alone gives 1.95 tasks and a mean peak of 197000 (89% of `session_tokens`).

## Evidence

- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`, `lines/4` and `join/4`: a row with `apps == []` becomes a line of its own, and no joiner is taken for it.
- `Watch.read/3` takes `apps` only from the contract's scenarios (`Gatehouse.OpenSpec.Contract.from_keys/1`).
- A replay of `Watch.lines` over RESHER main's `openspec/changes`: 173 of 173 startable changes name no app, and 119 of 173 have more runnable tasks than `line_tasks` (12) on their own.

## What Changes

- **The budget bounds a batch, not the join test or a count (`coding-loop/FR-051`).** The overlap and affinity tests order the tasks that may run next (overlap first, then the highest affinity) and no longer end a batch. `batch_tasks` is unset by default; a product that wants a count cap sets it. The model entry, tier, line and budget tests are unchanged. `coding-loop/FR-347` S2 to S4 and its `rotated` event for an affinity refusal become ordering scenarios when this change is approved.
- **A change with no app takes its write sets' keys (`coding-loop/FR-349`).** When a change's contract names no app, the watch takes its app set from the keys of its open tasks' write sets (`coding-loop/FR-347`: the apps its paths lie under and, by path from the repository root, each directory between that app's root, or the root, and each path). The Jaccard test against the line's first change uses those keys. A change whose open tasks name no path still runs in a line of its own.
- **The batch takes a line's next change by the same rule (`coding-loop/FR-051`).** When its own change has no task left that may run, the session takes the next task of the line's next change on the same model entry while the budget admits it.

## Non-Goals

- The estimate of `coding-loop/FR-052`. A task's size excluding the session's prefix is a code fix under the current spec text.
- `line_tasks` and the lock test of `coding-loop/FR-038`. A product with changes larger than `line_tasks` raises it in its own `.gatehouse.exs`.
- Running several changes in one session outside a line. Each change keeps its branch, review, finish gate and landing (`coding-loop/FR-032`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coder-sessions`: `coding-loop/FR-051` (the budget bounds a batch; the join tests order it), `coding-loop/FR-349` (a change with no app shares a line by its write-set keys).
