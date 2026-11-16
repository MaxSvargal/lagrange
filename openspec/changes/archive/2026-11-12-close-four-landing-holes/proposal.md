## Why

Four holes showed in the runs of 2026-11-11.

- `mix lagrange.land` rehearses the changes `LoopRehearsal.stale/1` names,
  and that lists only changes that already hold a `rehearsal.txt`. A change
  with none passes land, then the `loop.rehearsal` step of `prepush` fails
  with "rehearsal.txt is missing or rehearsed another tree".
- `mix gatehouse.openspec.task_commit` runs `git commit` itself, so the
  `test_integrity` guard of the plugin's commit hook does not see it, and an
  agent deleted tests through it unchecked.
- A `lagrange_loop_repos` row for a repository that is only a mirror, such as
  `ash_sdui`, still gets a clone and `mix lagrange.loop setup` on the host.
- A product whose `prepush` is a plain mix alias (RESHER) never writes
  `_build/prepush.passed`, so the pre-push hook refuses every push to `main`
  even after a green prepush.

A further hole, a task commit subject that outgrows the 72-character hook,
is already closed by `fit-a-task-commit-subject-in-72` (`coding-loop/FR-237`:
the subject is the task text alone), so this change leaves it.

## What Changes

- Landing rehearses every open change with a `rehearsal.txt` that is
  missing or records another tree (`coding-loop/FR-266`).
- `task_commit` runs `test_integrity` as an agent before it commits and
  refuses with the step's message (`coding-loop/FR-267`).
- A repository row may carry `checkout: false`: the host keeps its mirror and
  `git_insteadof` rewrites and makes no clone, no setup and no loop for it
  (`deployment/FR-305`).
- `mix gatehouse.passed.record GATE` records a pass for `HEAD` and exits 1 on
  a dirty tree; a product alias ends with it (`testing/FR-1191`).
- No new gate step.

## Non-Goals

- Changing `loop.rehearsal` itself or the hook's own check.
- Giving a mirror-only row a loop.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-266` and `coding-loop/FR-267`.
- `deployment`: adds `deployment/FR-305`.
- `testing`: adds `testing/FR-1191`.

## Impact

- `ops/lib/loop_rehearsal.ex`, `ops/lib/land.ex`, their tests; the
  `gatehouse.openspec.task_commit` task and its test;
  `packages/lagrange_host` (`LoopRows`, `loop_host` role, usage rules).
- Apps: lagrange_ops, gatehouse_openspec, lagrange_host, gatehouse.
