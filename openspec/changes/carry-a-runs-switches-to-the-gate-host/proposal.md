## Why

A gate run sent to the gate host carries the gate's name and nothing else.
`Gatehouse.HeavyRun.Remote.run/2` calls `stream(seat, [gate], bundle, started)`
(`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex`), so two switches the
caller sets locally are lost on the way:

- **`GATEHOUSE_KEEP_GOING=1`.** `lagrange-lane-gate` already takes
  `--keep-going`, and its unit sets `GATEHOUSE_KEEP_GOING` only from the row's
  `LANE_GATE_ENV`. A caller's `GATEHOUSE_KEEP_GOING=1` never reaches the unit,
  so the test step stops at its first red lane. The Lagrange train of
  2026-11-23 took six prepush rounds (1123s to 1123x) on host 217, each naming
  one new red, where one keep-going round would have named all of them
  (design.md, `## Evidence`).
- **`--files`.** `mix gatehouse.remote step:NAME --files ...` sends
  `step:NAME` alone. `lagrange-lane-gate` takes one argument for `step:*`, so a
  scoped step either runs `--all` on the host or falls back to the caller's
  machine.

## What Changes

- `Remote.run/2` passes `--keep-going` when the caller's environment holds
  `GATEHOUSE_KEEP_GOING=1`, and passes a step's `--files` list after the gate
  name (`testing/FR-1504`).
- `lagrange-lane-gate` takes `--files PATH...` after `step:*` and
  `precommit-step:*` and runs the step on those files instead of `--all`
  (`testing/FR-1504`).
- The default stays stop-at-first-red (`bound-the-prepush-plan-and-stop-it-at-the-first-red`).
  Only a caller that asks gets every failure.

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex`
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`
- Products pick it up on their next pin bump; host 217 needs a converge for the
  script.
