## Why

On 2026-11-08 the owner decided that a light run, a lane's `mix precommit`, must never wait on a heavy run, and that a loop host may hold two heavy runs at once. Today `Gatehouse.HeavyRun.yield/1` stops every `mix test` and every step boundary of `mix precommit` while a `mix prepush` holds the machine, so a lane sits idle for the 40 minutes a prepush takes. The machine count of one heavy run is also fixed, although a loop host has the room for two.

## What Changes

- **A light run never waits on a heavy run.** `Gatehouse.HeavyRun.yield/1`, `GATEHOUSE_HEAVY_YIELD` and the yield `Gatehouse.Tests.Recorder.attach/0` and `mix precommit` made are deleted. Not yielding was the escape hatch's behaviour; it is now the only one.
- **The number of heavy runs held at once is `GATEHOUSE_HEAVY_RUNS`, default 1.** A count that is unset, not an integer or below 1 means 1. The extra seats are loopback ports below the first, two apart, so the slot ports above it do not move.
- **The loop host sets it to 2.** The `loop_host` role writes `PREPUSH_HEAVY_RUNS` to `~/.config/lagrange/prepush.env` from `lagrange_loop_heavy_runs` (default 2), and `lagrange-prepush` starts its unit with `GATEHOUSE_HEAVY_RUNS` set to it.

## Non-Goals

- Changing `GATEHOUSE_MACHINE_SLOTS`, the scenario-slot count of `testing/FR-901`.
- Changing which commands are heavy, the Docker free-disk floor (`testing/FR-945`) or the wait record (`coding-loop/FR-169`).
- Scheduling the steps of `mix prepush` (`ops/lib/gates.ex`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: modifies `testing/FR-935`.
- `deployment`: adds `deployment/FR-257`.

## Impact

- `packages/gatehouse`: `Gatehouse.HeavyRun` loses `yield/1` and gains seats; `Gatehouse.Gates.main/3` no longer passes a `before_step:` callback; `Gatehouse.Tests.Recorder.attach/0` no longer waits.
- `packages/lagrange_host`: the `loop_host` role's defaults, `prepush.env.j2` and `files/lagrange-prepush`.
- `docs/agents/testing-runs.md`: the heavy-run paragraph.

## Consumers

- Every `mix precommit` and `mix test` run, which now start at once.
  Cost: a light run beside a heavy run shares the machine's CPU and Postgres; a heavy run's wall time may grow.
  Escape hatch: none for the wait, which is gone; `GATEHOUSE_HEAVY_RUNS=1` restores one heavy run at a time.
- `lagrange-prepush` units on a loop host, which hold up to two heavy runs.
  Cost: two Docker VM peaks side by side; the disk floor of `testing/FR-945` still refuses a run below it.
  Escape hatch: `lagrange_loop_heavy_runs: 1` in the host's variables.

## Assumptions

- The open changes `speed-up-the-dev-loop` and `share-the-machine-between-heavy-runs-and-agents` describe the yield this change removes. Whichever archives later restates `testing/FR-935` from this change's text.
