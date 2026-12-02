## Why

The loop's finish and landing gates run `prepush`, which stops every
suite lane not yet started at the first red lane
(`Gatehouse.FailFast`, `packages/gatehouse/lib/gatehouse/fail_fast.ex:37`, `bound-the-prepush-plan-and-stop-it-at-the-first-red`).
On a person's push that saves load. In the loop it costs a whole run per
red: the repair task sees one failure, and the next prepush, about an
hour on 217, finds the next one in a lane the first never started.

The watch on 217 runs with `GATEHOUSE_KEEP_GOING=1`, yet the gates still
stop: the watch's environment does not reach a loop's run unit.

## Evidence

MEASURED 2026-12-02, loop c19a711d (`run-agents-on-the-codex-cli`) on 217:

- prepush 4105 s red in `lagrange_loop-r7+1`, "not started after the
  first failure" for 10 lanes; prepush 1208 s red in `ops-r11`, 8 lanes
  not started; prepush 3501 s red in `lagrange_loop-r5`, 7+ lanes not
  started. Each red became its own repair task (finish-gate-1,
  finish-gate-2, finish-1) and its own prepush: 8814 s of red prepush for
  three findings one run could have shown.
- `ps` on 217: the watch is `GATEHOUSE_KEEP_GOING=1 mise exec -- mix
  lagrange.loop watch`; the gate logs still print "(GATEHOUSE_KEEP_GOING=1
  starts every lane)".

## What Changes

- **A loop gate runs every suite lane** (`coding-loop/FR-1980`): the
  runner's `prepush` finish and landing gates set keep-going for test
  lanes; a red cheap step (format, compile, the tree checks) still stops
  the run first, as `stop-a-prepush-at-its-first-cheap-red` says.
- **One repair takes every red** (`coding-loop/FR-1981`): the repair
  task's text lists the first error of every red lane of that run.

## Non-Goals

- Changing a person's `mix prepush`, which keeps stopping at the first red.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1980`, `coding-loop/FR-1981` (added).

## Metric

- Red loop prepush runs per landed change: 3 for c19a711d; target at
  most 1 red run per distinct set of failing lanes, falsified by a repair
  task naming a lane its previous prepush left not started
  (`coding-loop/FR-1980/S1`).

## Impact

- lagrange_loop: runner gate env; gatehouse: none beyond the existing
  `GATEHOUSE_KEEP_GOING` switch.
