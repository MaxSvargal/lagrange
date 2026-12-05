## Why

A loop's task commits live only in its slot worktree until the change
lands. The runner pushes to the mirror at a landing alone
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1368`, `push/2`,
called for the base), so a run that stops before it lands leaves its work
on one disk where no other run, seat or orchestrator can see it. On
2026-12-04 a run kept three task commits local and a dependent chain
waited 14 hours on them, and a dead loop's slot then refused five later
runs (`## Evidence`).

## What Changes

- **A pushing host pushes the run's branch to the mirror after each task
  commit (`coding-loop/FR-1988`).** When a task commit succeeds on a host
  whose config holds `push: true` and whose `origin` is the mirror on the
  host (`Land.mirror/1`), the runner pushes `HEAD` to
  `loop/<change>/<run>` on `origin`, with a lease on the sha it pushed
  last. A failed push is recorded and retried at the next commit; it never
  parks the run.

## Non-Goals

- Landing or merging a run's branch: landings stay as
  `coding-loop/FR-1545` and `coding-loop/FR-892` push them.
- Why the dead loop's slot refused the next runs: `Slot.switch/4` already
  cleans untracked files (`coding-loop/FR-1952`); that refusal is not
  explained here and needs its own reading.
- Pushing from a host without a mirror on it: `Land.mirror/1` keeps its
  rule.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1988`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: one push after
  `commit_or_park/5` returns `{:ok, sha, _}`, and a `branch_pushed` /
  `branch_push_failed` event.
- `packages/lagrange_loop/lib/lagrange/loop/status.ex`: the run line names
  an unpushed head.

## Metric

`loop_task_commits_only_on_one_host`: task commits of runs that are not
landed and are not on the mirror's `loop/*` refs, counted on 217 at a
sweep. Target 0 for a run older than its last commit by one minute.

## Evidence

Dated 2026-12-04, on the loop host 217.194.148.240.

| What | Where |
|---|---|
| Three task commits kept only in the slot | run `loop/start-a-repair-run-on-a-red-main/eb9016b7` |
| A chain waited on them | 14 hours |
| A dead loop left untracked files in its slot | loop 1edf6e15, slot `lagrange-791e6889/2` |
| Five later runs failed in that slot | `worktree_failed` (`Runner.not_placed/3`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:467`) |
| The runner pushes the base only | `packages/lagrange_loop/lib/lagrange/loop/runner.ex:1368` `push/2`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:1242` `push_mode/2` |
| The run branch name | `packages/lagrange_loop/lib/lagrange/loop/worktree.ex:18` (`loop/<change>/<run>`) |
