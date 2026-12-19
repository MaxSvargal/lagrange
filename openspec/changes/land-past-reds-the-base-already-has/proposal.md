## Why

Owner, 2026-12-19, approving batch hotfix landings with precommit after the push (translated): "The main thing is that a red main blocks nobody, as it has before." Earlier rule (owner 2026-12-14, `never-hold-development-on-anything-but-precommit`): only a lane's precommit and the merged tree's precommit may refuse; a red main is asynchronous fix-forward.

## Evidence

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: `land_here/3` sends a red grade to `fix/6` (`land_red`), and `finish_change/5` sends a red finish gate to `finish_red`, whatever the base fails.
- `packages/lagrange_loop/lib/lagrange/loop/gate_class.ex`: a log saying "on the base branch" is `{"harness", "base-red"}`.

Gap: a merged tree also fails on reds `main` already has, the same failing steps or tests. `Lagrange.Loop.Runner` sends every red of the finish gate and of the landing's grade to the change's repair, so while `main` is red each change spends its repairs on a red it did not cause and then parks, and the parks read as the change's. `Lagrange.Loop.GateClass` classes a log saying "on the base branch" as `harness`/`base-red`, which reruns and parks the task instead.

## What Changes

- **A red the base has is not the change's (`coding-loop/FR-10312`).** The finish gate and the landing's grade compare their failures (failing steps, failed test ids) with the base commit's; a subset passes, records `inherited_red` with the shared failures and keeps the base's `red:SHA` item (`coding-loop/FR-274`) open. Any other red goes to repair as before. Repair-main runs go through the same finish and landing.
- **The base's failures (`coding-loop/FR-10313`).** The newest conclusive `gate_run` of the gate on the base's tree (another change's run, or a base run); with none, one base run in a throwaway worktree on the gate's route, recorded as a `gate_run` of task `base`: the cache per base commit.

It extends `coding-loop/FR-10026` (a train red only where its base is red lands) from the land queue's lander to the runner's own finish and landing.

## Non-Goals

- The `base-red` class of `Lagrange.Loop.GateClass` for a task gate; a task's commit already passes on its base's static reds (`let-a-task-commit-pass-on-reds-its-base-already-has`).
- Narrowing the repair prompt of a mixed red to the failures the base lacks.

## Capabilities

### Modified Capabilities

- `landing`: `coding-loop/FR-10312` and `coding-loop/FR-10313` added.

## Metric

- Landings held or repaired for reds `main` already has: every finished run while `main` is red; target 0.

## Impact

- `packages/lagrange_loop`: `runner.ex`, `inherited_red.ex` (new), `test/support/loop_case.ex` (`base_check:`, the base green by default).
