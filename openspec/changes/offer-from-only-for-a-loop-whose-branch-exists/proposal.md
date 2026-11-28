## Why

The hint is built at `lagrange@b95fb3eac:packages/lagrange_loop/lib/lagrange/loop/watch.ex:730` (see `## Evidence`). `mix lagrange.loop inbox` tells the orchestrator to run `mix lagrange.loop run CHANGE --from LOOP` for a loop whose branch `loop/CHANGE/RUN` no longer exists. `run` then fails: `from/3` raises an `ArgumentError` that nothing rescues on this path, so the orchestrator gets a stack trace through the mix task instead of a line. The hint is wrong at the source and the refusal is loud, so the orchestrator loses a turn each time.

Open drafts checked first (`inbox`, `--from` over open proposals): none covers it.

## Evidence

- MEASURED 2026-11-28 (orchestrator run, not re-run by this lane): `mix lagrange.loop run skip-a-precommit-the-tree-already-passed --from 7c7ac6e9` raised `ArgumentError` with a stack trace through `lagrange@b95fb3eac:packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1516` (the `Runner.run` call), after `inbox` offered that line.
- Code: the hint is built from the loop row alone: `from = if loop, do: " --from #{String.slice(loop.id, 0, 8)}", else: ""` (`lagrange@b95fb3eac:packages/lagrange_loop/lib/lagrange/loop/watch.ex:730`); the same text is built in `packages/lagrange_loop/lib/lagrange/loop/stalls.ex:196`, `packages/lagrange_loop/lib/lagrange/loop/failures.ex:169`, `packages/lagrange_loop/lib/lagrange/loop/crashes.ex:198`, `packages/lagrange_loop/lib/lagrange/loop/stop.ex:187` and `packages/lagrange_loop/lib/lagrange/loop/watch.ex:1379`. None checks `refs/heads/loop/CHANGE/RUN`.
- Code: `from/3` raises when a branch is missing, with a one-line message that already names the fix (`lagrange@b95fb3eac:packages/lagrange_loop/lib/lagrange/loop/runner.ex:573`); the only rescue of `ArgumentError` is in the config reader (`lagrange@b95fb3eac:packages/lagrange_loop/lib/lagrange/loop/runner.ex:183`), not around `from/3`.

## What Changes

- **`coding-loop/FR-1598`: `--from` is offered only for a loop whose branch exists, and `run` refuses a missing branch with one line.** Each place that writes `run CHANGE --from LOOP` first checks `refs/heads/loop/CHANGE/RUN` and writes `run CHANGE` when the branch is gone. `run --from` with a missing branch or an unknown loop ends with one `mix` error line (the existing message) and exit status 1, with no stack trace.

## Non-Goals

- Recreating a deleted branch from kept refs.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1598`.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/watch.ex` and the five modules that write the hint, and `lagrange.loop.ex`.
  Cost: one `git rev-parse` per hint.
  Escape hatch: none needed.

## Metric

| Item | Baseline | Target |
|---|---|---|
| `--from` hints for a gone branch | 1 seen (7c7ac6e9) | 0 |
| `run --from` refusals with a stack trace | 1 | 0 |

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/{watch,stalls,failures,crashes,stop,runner}.ex`, `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`.
