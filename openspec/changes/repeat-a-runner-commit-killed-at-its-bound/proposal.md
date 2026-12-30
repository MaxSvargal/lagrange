## Why

Runs 05787110, bfe275f9 and 8606fc85 ended whole because one `git commit` of the runner was killed at its bound. The commit's hook ran the guards through Mix, which compiled the product first. `0f23a78c0a` gave two of the runner's commits an hour and let a refused split park. Every other commit of the runner still had 600 seconds (`packages/lagrange_loop/lib/lagrange/loop/git.ex:18`), those of a plan run and of a merged base raise, and none was made again although a commit is repeatable.

## What Changes

- **`coding-loop/FR-12439`**: a commit the runner makes is bounded at an hour wherever it is made, is made once more when it was killed at its bound, and a second kill names what the hook was doing.
- **`coding-loop/FR-10319`** names that bound beside the other two.

## Non-Goals

- A shorter hook. The second try goes on with the build the first one left.
- A retry of a commit in a person's checkout, where another git may hold the index lock.
- The task commit of `Gatehouse.OpenSpec.TaskCommit`, which has no bound.
- An ask of its own for a commit killed twice: it parks as a refused commit does today.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-12439`; MODIFIED `coding-loop/FR-10319`.

## Impact

- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/git.ex`; the bounds of their own in `worktree.ex` and the unlock in `runner.ex` go.

## Consumers

- The person who waits for a change: its run survives a slow hook.
  Cost: a hook that never ends holds its run for two hours before it parks.

## Metric

| Item | Baseline (from the brief of 2026-12-30) | Target |
|---|---|---|
| Runs ended by a commit killed at its bound | 3 | 0 |
