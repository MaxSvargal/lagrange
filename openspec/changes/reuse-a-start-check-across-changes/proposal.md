## Why

The loop runs the same start check on the same tree once per change,
because the reuse of `coding-loop/FR-526` is keyed by the change and
takes only a red. MEASURED 2026-11-18 on the dev1 loop host (16 cores),
from the loop database's `gate_run` events and the gate logs of the day:

- RESHER tree `77c7698e`, a fresh branch off `main` and so the same tree
  for every change cut from it, got the `precommit` start check 5 times
  for 5 different changes. Each took about 58 minutes (`duration_ms`
  3516350) and each was red. Four of the five runs, about 3.9 hours of
  gate wall time, judged a tree, base and environment that already held
  that red.
- Lagrange tree `408b570a` got the start check 7 times for different
  changes, all green. Six of them repeated a verdict the database held.

`Lagrange.Loop.Runner.reused/3` (`loop/runner.ex:1474-1492`) filters `gate_run` events by
`change == task.change`, and `recorded_red/1` takes only `red_agent` or
`red_person`. Design D5 of `stop-spending-gates-on-reds-a-turn-cannot-move`
left greens out on purpose ("green skips stay with `testing/FR-1113`").
Neither the change nor the colour of the verdict changes what a gate
does on a given tree, base and environment: the gate does not read the
change name (`GATEHOUSE_CHANGE` feeds only the event context), and the
fingerprint already drops it.

## What Changes

- **The reuse key leaves the change out (`coding-loop/FR-550`).** A check
  is reused from the newest `gate_run` of the repository on the same
  gate, tree, base commit, environment fingerprint and machine, whichever
  change recorded it. Each `gate_run` records the machine it ran on; an
  event without one is never reused. A check on a profile's
  `verify_host` is never reused. The `check_reused` event names the
  change that recorded the reused run.
- **A green start check is reused too (`coding-loop/FR-551`).** A green
  on the same key stands for a task's start check. It never stands for
  the check after a coder turn, and it never replaces the hand-back or
  landing gate, which still run on the lane head.
- FR-526 keeps its other rules: exit 75 and `harness` runs are never
  reused, the stall park of S5 stays per task, and a turn that made no
  edit still stalls.

## Non-Goals

- Reading the verdict store of `record-one-verdict-per-tree`
  (`gates/FR-048` to `gates/FR-051`). Its key holds no base and no
  environment; design D1 says why this change keeps the loop database.
- Changing the environment fingerprint of design D4 of
  `stop-spending-gates-on-reds-a-turn-cannot-move`.
- Reusing a check across machines or repositories, or on a verify host.
- Retrying a flaky test. A flake is the quarantine's (`testing/FR-050`).
- The commit gate's own tree skip (`testing/FR-1113`), which is
  untouched.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: the start check reuse is keyed by repository, gate,
  tree, base, environment and machine instead of by change, and takes a
  green as well as a red for a start check.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Runner` (`reused/3`,
  `recorded_red/1` becomes `recorded/2`, `trace/5` records `host`,
  `reused!/4` names the change).
- No resource, attribute or migration: `host` is a new field in the
  `gate_run` event's `data`; older events lack it and are not reused.
- Products: none. A product's loop takes it with the next pin bump; the
  saved gate time is RESHER's and Lagrange's alike.
