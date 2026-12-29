## Why

On 2026-12-10 the RESHER loop on 178 made no task commit for 22 hours. `mix lagrange.loop status` showed the wall-time precommit reds (exit 124, 3600 s to 4600 s) and a deps fetch failure ("fatal: reference is not a tree: 39113bdf38" on the 130 route) as `red_agent`, 2.1 h, while `mix lagrange.loop metrics --gate-time` showed the same runs as `harness`, 2.04 h. Two readings of one run disagree, and the status line sends the reader to the coder for a fault of the environment.

The cause is `Lagrange.Loop.Runner.outcome/2` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:5901`): it returns `harness` only when the check's environment kind is `harness` or `slot`. The class of `coding-loop/FR-1925` (read from the run's exit, steps and log) is not consulted, so a run whose class is `harness` but whose check carries no environment kind falls to `red_agent`.

## What Changes

- **`coding-loop/FR-527` (modified): a gate run whose `coding-loop/FR-1925` class is `harness` has the outcome `harness`**, as one whose environment kind is `harness` already has.
- **`coding-loop/FR-2256` (added): a deps fetch failure ("reference is not a tree", a missing commit on the fetch route) is its own cause in the `coding-loop/FR-1925` report**, not "unknown".

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-527 (modified), coding-loop/FR-2256 (added).

## Non-Goals

- No change to the class rules of `coding-loop/FR-1925` themselves.
- No change to `person_red` or to `capped`.

## Metric

- Gate hours in `status` as `red_agent` whose `coding-loop/FR-1925` class is `harness`: 2.1 h on 2026-12-10, target 0.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Runner.outcome/2`, the cause rules behind `coding-loop/FR-1925`, and their tests.
