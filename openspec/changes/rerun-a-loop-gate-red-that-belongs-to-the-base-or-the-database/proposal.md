## Why

A loop's gate can fail for a reason that is not the run's: the base already holds the red (a baseline row "raised on the base branch"), or the database has no free connection. The runner parks both as "the gate failed and named no step, a harness fault" (`lagrange@fc93b5d25:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2455`), so each one needs a person's answer, although the cure is mechanical: merge the base and rerun, or wait and rerun.

Open drafts and approved changes checked first (`base branch red`, `on the base branch`, `connection limit`, `rerun`, `base red` over proposals): `classify-host-parks-by-refusal-timeout-and-db` (approved, `coding-loop/FR-809`) classifies a connection-exhaustion park as a host park for the breaker but does not rerun it; `rerun-only-load-sensitive-steps-on-overload` (approved) reruns load reds only; `attribute-repeat-failures-to-the-base` (approved) reruns a flaky test at the base, in the gate, not in the loop; `bound-a-gate-runs-connections-by-its-cluster` (approved) bounds the cause on the gate side. None makes the runner act on a base red or a connection red of a loop gate.

## Evidence

- MEASURED 2026-11-28 (RESHER inbox triage `~/lanes/rsinbox-1128.md`, section D5): 14 `config/cyrillic_baseline.tsv ... raised ... on the base branch` rows in each of the gate logs `/home/dev1/loops/_loop/gates/db59657d-precommit-3c1a6ab.log`, `/home/dev1/loops/_loop/gates/12c7150f-precommit-de87fc4.log`, `/home/dev1/loops/_loop/gates/a1b74b57-precommit-817606b.log` and `/home/dev1/loops/_loop/gates/b567dc16-precommit-c8134a4-5.log`. The base fix b7277509 was already on main.
- MEASURED 2026-11-28 (same section): /home/dev1/loops/_loop/gates/db59657d-precommit-9540568.log line 621 reads "free 0 of 200 connections".
- Code: the refusal text for a red with no named step is built at `lagrange@fc93b5d25:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2455`.

## What Changes

- **`coding-loop/FR-1608`: a gate red whose text says "on the base branch" is answered by a merge and a rerun.** The runner merges the base as a published ref (`coding-loop/FR-1606`) and reruns the gate once; a second red of the same text parks as before, naming that the base was merged.
- **`coding-loop/FR-1609`: a connection-limit red is rerun after a wait.** A gate red whose text names no free connections is rerun after the wait the load waits use, up to the limit of those waits, before it parks. The park names the step, or says that none was named and quotes the log line.

## Non-Goals

- Changing which step a gate names (the gate's own step naming).
- Fixing a base red.
- Raising PostgreSQL's connection limit.

## Capabilities

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1608` and `coding-loop/FR-1609`, beside `coding-loop/FR-809`.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (the gate result handler): every loop run with a gate red.
  Cost: one extra gate run per base or connection red, at most one rerun each.
  Escape hatch: none needed; a red of any other text parks as before.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Runs parked on a base red or a connection red (2026-11-28) | 5 gate logs | 0 needing a person |

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `packages/lagrange_loop/lib/lagrange/loop/gate.ex`.
