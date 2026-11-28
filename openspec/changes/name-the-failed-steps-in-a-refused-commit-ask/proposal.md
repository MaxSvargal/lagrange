## Why

When the repository's hook refuses a task commit, the runner parks the run on an ask built from the first five lines of the hook's output (`lagrange@b95fb3eac:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2546`, `Enum.take(5)`). In an umbrella the first lines are the `==> app` headers of the gate log, so the ask shows no cause: the failed step and the fix line are lower in the output. A person or the orchestrator reading the ask cannot tell a red from an environment fault and has to open the log by hand.

Open drafts and changes checked first. `name-only-the-failed-steps-to-a-coder` (draft) is about the findings the coder is resumed with after a red check (`Gate.parse/2`), not the ask of a refused commit, so it does not cover this. `judge-a-refused-task-commit-by-its-cause` (approved, `coding-loop/FR-826`) routes a hook red that names a step to the coder, but its task list is unticked on main and it keeps the person ask for output that names no step; this change makes that remaining ask readable, and the ask of a step-less refusal too.

## Evidence

- MEASURED 2026-11-28 (orchestrator count, not re-read by this lane): 16 runs of 13 changes waited on a refused-commit ask whose five lines were umbrella `==> app` headers; the cause (`registries` FAILED) was below the cut.
- Code: `lines = output |> String.split("\n", trim: true) |> Enum.take(5)` and the ask text `the repository's hook refused the KIND commit of TASK:` (`lagrange@b95fb3eac:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2546`, `:2548`). The hook ends its output with its own lines naming the tree, the exit code and the log path (`lagrange@b95fb3eac:packages/gatehouse/priv/githooks/pre-commit:172`), after the gate's output that `cat "$log"` prints.
- MEASURED, loop f1664faf, hook verdict on tree `8619c183`: the failed step and its finding are one row of `verdicts.jsonl` (`step registries`, `6 computed keys not checked`), readable without any of the five lines.

## What Changes

- **`coding-loop/FR-1597`: the ask of a refused task commit names the failed steps and the fix line.** The ask lists each failed step of the hook's gate with its first finding line, read as `Lagrange.Loop.Gate.parse/2` reads a check (`lagrange@b95fb3eac:packages/lagrange_loop/lib/lagrange/loop/gate.ex:257`), and the hook's own last lines (verdict, tree, log path, fix line). It keeps at most ten lines of this, and never `==> app` headers. When the output names no step, the last five lines replace the first five.

## Non-Goals

- Routing a named red to the coder (`judge-a-refused-task-commit-by-its-cause`).
- Changing the hook's output.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1597`, beside `coding-loop/FR-606`.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (`refused/5`): every parked refused commit.
  Cost: a longer ask, up to ten lines.
  Escape hatch: none needed.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Refused-commit asks that show no failed step (2026-11-28) | 16 runs of 13 changes | 0 |

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (`refused/5`), `Lagrange.Loop.Gate`.
