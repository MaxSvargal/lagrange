## Why

The owner said on 2026-11-29 (translated) that the gate time spent red or on environment failures, 66% by their count, needs its own work, starting with research. Lane lggatered-1129 measured it from the loop's `gate_run` events in `lagrange_loop_dev1` (815 runs of RESHER and Lagrange, 2026-11-22 07:56Z to 2026-11-29 07:05Z) and from the trainq events (256 trains), classifying each run from its gate log by ordered rules (design.md, `## Evidence`):

- Loop gates: 427.7 h. Green 121.6 h (28.4%), harness or environment 221.7 h (51.8%), a rule or lint a cheap step could catch 39.2 h (9.2%), a flaky test 19.0 h (4.4%), a real defect of the change 26.1 h (6.1%).
- Trains: 141.4 h of gating, 86.8 h of it red (61.4%). Loop and trains together: 70.1% of 569 gate hours were not green.
- The largest single cause is test timeouts at load: 100.5 h in 71 runs whose failed tests timed out (`ExUnit.TimeoutError`) on the loop host at a median load of 73 over its ceiling of 24. Two whole-tree scans, `ops/test/promoted/extract_the_design_libraries/design_libraries_test.exs:70` and the `today's package tests hold no builder word` test of `ops/test/promoted/make_the_framework_tests_open_source_ready/package_tests_test.exs`, timed out in 47 and 43 runs of 31 and 28 changes.
- 14 runs (25.1 h) are recorded `red_agent` although their gate exited 0: the overload rerun passed on the check host, and `outcome/2` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3889`) calls a run green only when the exit is 0 and the first check passed.
- After a harness red, a coder turn changed the tree 99 times (median 54 min to the next gate run): the loop hands environment reds to the agent as if they were the change's.

Most of the fixes are approved and unbuilt (`rerun-only-load-sensitive-steps-on-overload`, `rerun-a-loop-gate-red-that-belongs-to-the-base-or-the-database`, `keep-one-flake-ledger-and-owned-quarantines`, `raise-a-lagging-product-pin-from-the-steward`, `skip-a-precommit-the-tree-already-passed`), or sit on lanes (`keep-every-check-off-the-agents-host` on `lane/lgroute178-1129`, the two scan fixes on `lane/lgtimeouts-1129`). What no change has is the measurement itself: nothing records why a gate run was red, so the 66% was a guess, the build order of those changes cannot follow their share, and nothing tells whether a landed fix removed its share. Nor does any change keep a harness red away from the coder for every harness cause; the approved base and database rerun covers two causes of fifteen.

## What Changes

- **Every gate run carries its class and cause, and the loop reports gate time by class (`coding-loop/FR-1925`).** The runner records `class` (`green`, `defect`, `lint`, `flaky` or `harness`) and `cause` (a token from a closed list) on each `gate_run` event, from the step results and the gate log, by the ordered rules of design.md D2. A run whose gate exited 0 is `green` whatever its first check said. `mix lagrange.loop metrics --gate-time` (read-only) prints, per day, the hours of each class and cause, the hours of runs on a tree and base that the change's previous run of the same gate already judged, and the 20 failing tests seen in the most distinct changes.
- **A harness red goes back to a seat, not to the coder (`coding-loop/FR-1926`).** A gate run of class `harness` starts no coder turn. The runner runs the same tree once more on a seat where the cause can have cleared (a seat under its load ceiling, a free database, ready dependencies) and, on a second harness red, parks the task as `harness:<cause>` with an alert to the orchestrator. Reds of class `lint`, `defect` and `flaky` go to the coder as today.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1925` and `coding-loop/FR-1926` (added).

## Non-Goals

- Building the approved changes listed in Why: the fix plan of the lane report lggatered-1129.md orders them by measured share per effort; this change gives each its measurement.
- Fixing flaky tests: the flake ledger of `keep-one-flake-ledger-and-owned-quarantines` owns them; this change names them.
- The trainq bridge: it lives outside the platform. Its reds are measured in the report, and the platform train (`keep-one-train-in-flight`) can call the same classifier.
- Moving checks off the loop host: `keep-every-check-off-the-agents-host` does that.

## Metric

- Share of loop gate hours not green, per week: 71.6% for the week to 2026-11-29. Target under 35% four weeks after the plan's first five items land.
- Hours of `harness` runs followed by a coder turn: 99 rounds that week. Target 0.
- Probe: `mix lagrange.loop metrics --gate-time --days 7 --json` on the loops host prints a `classes` object whose `harness` hours divided by the total are under 0.2 (exit 0, read-only).
- Owner: orchestrator.

## Impact

- `packages/lagrange_loop`: a new module `Lagrange.Loop.GateClass` (ordered rules over a check and its log), its call where the runner records `gate_run` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3889`), the `--gate-time` option of `mix lagrange.loop metrics`, and the harness branch of the runner's red handling (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3582`).
- No gatehouse change: the step results and the reaction words of `packages/gatehouse/lib/gatehouse/gates.ex:1136` are read as they are.
