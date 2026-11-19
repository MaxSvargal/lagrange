## ADDED Requirements

### Requirement: `verification/FR-1351` - reds are reported by cause, false reds apart

`mix gatehouse.metrics` SHALL report the red gate runs of the window by cause, each counted once in this order: `lost` and `environment` and `overload` by the run's class (`coding-loop/FR-354`) or its steps' status; `flaky` when every failed step has a `step_flake` on the same tree; `drift` when the same gate passed on the same tree before with a different `env` (`testing/FR-1387`); `defect` otherwise. It SHALL report flaky and overload together as false reds, and their share of all reds.

#### Scenario: a red on a known-green tree with a new toolchain is drift {#verification/FR-1351/S1}
- **GIVEN** gate `prepush` green on tree `t` with env `e1`, then red on `t` with env `e2` and no `step_flake`
- **WHEN** the metrics run
- **THEN** the red counts as `drift`, not `defect`

#### Scenario: a red that passes on rerun is a false red {#verification/FR-1351/S2}
- **GIVEN** 10 reds in a week: 6 with no rerun, 3 followed by a `step_flake` on the same tree, and 1 of class `load`
- **WHEN** the metrics run
- **THEN** they read 6 `defect`, 3 `flaky`, 1 `overload` and false reds 4 of 10

### Requirement: `verification/FR-1352` - a lane's setup is timed

`mix gatehouse.lane.new` SHALL append a `lane_setup` event for the lane with the seconds it spent creating the worktree, copying `deps/` and `_build/`, and running the session hook, and their total, and whether the build it copied was warm. `mix gatehouse.metrics` SHALL report the median and 90th percentile of the total per week.

#### Scenario: a new lane records each stage {#verification/FR-1352/S1}
- **GIVEN** a fixture checkout with a built `_build/`
- **WHEN** `mix gatehouse.lane.new l1` runs
- **THEN** one `lane_setup` event names lane `l1`, holds the three stage seconds summing to its total, and `warm` true

### Requirement: `verification/FR-1353` - task lines rewritten after a change started are counted

The metrics SHALL count, per change, the task lines of its `tasks.md` whose text changed in a commit after the change's first `lane_started` event, ignoring a change to the checkbox alone, beside the SCR files counted by `verification/FR-1130`.

#### Scenario: a ticked task is not a rewrite {#verification/FR-1353/S1}
- **GIVEN** change `c` whose lane started, then a commit ticking task 1.1 and a commit changing the text of task 1.2
- **WHEN** the metrics run
- **THEN** `c` reads 1 task rewritten after start

### Requirement: `verification/FR-1354` - tokens per landed task are reported by model

The metrics SHALL report, for the window, the tokens and list-price USD of `agent_usage` events per model, and each model's tokens over the window's landed tasks of `verification/FR-1132`, with unpriced usage shown as in `FR-1132`. Landing SHALL append one `task_landed` event per task it lands on main, with its repository, change, task, landed commit and the change's approval time, and the metrics SHALL take the window's landed tasks from these events when any are present, and from the git history of main otherwise.

#### Scenario: two models share one landed task {#verification/FR-1354/S1}
- **GIVEN** a window with 4 landed tasks and usage of 400 000 tokens on `opus-5` and 100 000 on `sonnet-5`
- **WHEN** the metrics run
- **THEN** they read 100 000 tokens per landed task for `opus-5` and 25 000 for `sonnet-5`

#### Scenario: landed tasks come from landing events {#verification/FR-1354/S2}
- **GIVEN** no git history and a window with 3 `task_landed` events of change `c` and 300 000 `opus-5` tokens
- **WHEN** the metrics run
- **THEN** they read 3 landed tasks for `c` and 100 000 tokens per landed task for `opus-5`
