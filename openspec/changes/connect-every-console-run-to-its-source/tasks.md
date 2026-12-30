## 1. Writers

- [x] 1.1 Write `observability/FR-039/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/state_reporter_gate_runs_test.exs` and `packages/gatehouse/test/gatehouse/gate_runs_file_test.exs`; red with no file and no subject. Then make the gate runner keep `gatehouse/gate-runs/<id>.json` while a run runs and make `Lagrange.Loop.StateReporter` send it as `gate.run/<id>`. Verify S1 and S2. Oracle: a run that fails still removes its file. {tokens: 30000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/gate_runs_file_test.exs`; `cd packages/lagrange_loop && mix test test/lagrange/loop/state_reporter_gate_runs_test.exs` (2 tests, 0 failures each).
  Fault-injection: packages/gatehouse/lib/gatehouse/gate_runs.ex -- in held around `Gatehouse.Gates` run_steps: the running file left in place when a step fails
  Caught-by: packages/gatehouse/test/gatehouse/gate_runs_file_test.exs:80 -- "a failed run removes its running file"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex -- a gate-run file older than a day still reported
  Caught-by: packages/lagrange_loop/test/lagrange/loop/state_reporter_gate_runs_test.exs:66 -- "a stale gate run is not reported"
- [x] 1.2 Count the loop turns of the last 7 days that started a subagent from the loop host's turn logs and record it in design.md `## Evidence` as MEASURED. Then write `observability/FR-040/S1` first in `packages/lagrange_loop/test/lagrange/loop/runner_agent_runs_test.exs` over a recorded stream; red with no file. Make the loop runner open a subagent file on the `tool_use` that starts one and remove it on its `tool_result`. Verify S1. Oracle: two parallel subagents in one turn give two files. {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/runner_agent_runs_test.exs` (1 test, 0 failures); 0 of 641 loop sessions in 7 days started a subagent (design.md `## Evidence`).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the file keyed by turn instead of by tool use id
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_agent_runs_test.exs:27 -- "two subagents of one loop turn are two runs"
- [x] 1.3 Write `observability/FR-040/S2` first in `packages/lagrange_observability/test/lagrange/observability/runs_test.exs` and a case in `packages/gatehouse_openspec/test/claude_plugin_test.exs`; red with no event and no subject. Then make `agent-run.sh` append `agent_run` start and stop events and add `Lagrange.Observability.Runs`, called where `Lanes.put/2` is, deriving `agent.run/<source>/<id>`. Verify S2. Oracle: a start with no stop closes after a day. {tokens: 35000}
  Verify: `cd packages/lagrange_observability && mix test test/lagrange/observability/runs_test.exs`; `cd packages/gatehouse_openspec && mix test test/claude_plugin_test.exs` (3 tests and 29 tests, 0 failures).
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/runs.ex -- a stop event ignored, the run kept running
  Caught-by: packages/lagrange_observability/test/lagrange/observability/runs_test.exs:72 -- "a subagent stop closes its run"
- [x] 1.4 Write `observability/FR-041/S1` and `S2` first in `packages/lagrange_host/test/host_deploy_events_test.exs` and `packages/lagrange_observability/test/lagrange/observability/runs_test.exs`; red with no event. Then make `mix host.deploy` append `deploy_run` at its start and end with target, sha and outcome, and derive `deploy.run/<target>` in `Runs`. Verify S1 and S2. Oracle: a failed deploy closes with `failed`, not `ok`. {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test test/host_deploy_events_test.exs`; `cd packages/lagrange_observability && mix test test/lagrange/observability/runs_test.exs` (2 tests and 5 tests, 0 failures).
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.deploy.ex -- the end event written only on success
  Caught-by: packages/lagrange_host/test/host_deploy_events_test.exs:45 -- "a failed deploy records its end"
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/runs.ex -- every deploy end read as `ok`
  Caught-by: packages/lagrange_observability/test/lagrange/observability/runs_test.exs:131 -- "a failed deploy closes failed, not ok"
- [x] 1.5 Write `observability/FR-042/S1` first in `packages/lagrange_loop/test/lagrange/loop/state_reporter_land_test.exs`; red with a bare `closed`. Then make the reporter close a `land.entry` with the outcome `Gatehouse.OpenSpec.Land` recorded for it (status, step, finding). Verify S1. Oracle: an entry gone with no outcome closes as `closed` with no step. {tokens: 20000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/state_reporter_land_test.exs` (2 tests, 0 failures).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex -- the outcome of the previous entry of the same branch used
  Caught-by: packages/lagrange_loop/test/lagrange/loop/state_reporter_land_test.exs:66 -- "a landing closes with its own outcome"

## 2. Console

- [x] 2.1 After 1.4, write `monitoring-console/FR-021/S1` and `S2` first in `apps/lagrange_console/test/lagrange_console_web/overview_test.exs`; red with the fixed mark. Then show the last `deploy.run` per target on Overview with its outcome and age, and an empty state naming why when none was reported. Verify S1 and S2. Oracle: a running deploy shows as running, not as its previous outcome. {tokens: 25000}
  Verify: `cd apps/lagrange_console && mix test test/lagrange_console_web/overview_test.exs` (5 tests, 0 failures).
  Fault-injection: apps/lagrange_console/lib/lagrange_console/work.ex -- in `Work.deploys/3`, read by overview_live.ex: the first deploy per target shown instead of the last
  Caught-by: apps/lagrange_console/test/lagrange_console_web/overview_test.exs:91 -- "Deploys shows the last deploy per target"
- [x] 2.2 After 1.5, write `monitoring-console/FR-022/S1` and `S2` first in `apps/lagrange_console/test/lagrange_console_web/overview_test.exs`; red with the fixed marks. Then fill the land queue's "Cheap checks" with the landing entry's steps and their times from its changes, and "Recent" with the outcomes closed in the last 24 hours. Verify S1 and S2. Oracle: a `waiting` outcome is not shown as landed. {tokens: 30000}
  Verify: `cd apps/lagrange_console && mix test test/lagrange_console_web/overview_test.exs` (8 tests, 0 failures).
  Fault-injection: apps/lagrange_console/lib/lagrange_console/work.ex -- every closed entry counted as landed
  Caught-by: apps/lagrange_console/test/lagrange_console_web/overview_test.exs:153 -- "Recent shows each landing's outcome"
- [x] 2.3 After 1.1 to 1.4, write `monitoring-console/FR-023/S1` and `S2` first in `apps/lagrange_console/test/lagrange_console_web/metrics_test.exs`; red with the old labels. Then name each figure's writer, add `lane.run`, `gate.median`, `task_landed`, `agent_usage` and `lane_setup`, and count a state figure from its changes in the range. Verify S1 and S2. Oracle: a subject changed three times in the range counts 3. {tokens: 25000}
  Verify: `cd apps/lagrange_console && mix test test/lagrange_console_web/metrics_test.exs` (4 tests, 0 failures).
  Fault-injection: apps/lagrange_console/lib/lagrange_console/catalog.ex -- a state figure counted from the subjects that exist now
  Caught-by: apps/lagrange_console/test/lagrange_console_web/metrics_test.exs:35 -- "a state figure counts its changes in the range"
  Fault-injection: apps/lagrange_console/lib/lagrange_console/catalog.ex -- `lane.run` left out of the catalog
  Caught-by: apps/lagrange_console/test/lagrange_console_web/metrics_test.exs:61 -- "every kind a page reads is in the catalog"

## 3. Proof

- [x] 3.1 Run `mix precommit` and `openspec validate connect-every-console-run-to-its-source --strict`. Verify both exit 0. The three live records of this task are 119.1 of `verify-finished-changes-on-their-hosts`. {no-behavior: gate runs} {tokens: 15000} {tier: standard}
  Verified 2026-12-31 on main 1bc0df232e: `openspec validate connect-every-console-run-to-its-source --strict` exit 0, `mix gatehouse.openspec.ids` exit 0 (0 collisions), `mix openspec.check` exit 0. The 8 test files this file names in `Caught-by:` pass; one of them failed on main (a page read the kind `loop.plan`, absent from the catalog) and passes with the figure added here. `MIX_ENV=test mix compile --warnings-as-errors` exit 0, `mix gatehouse.step source_rules,format` passed. `mix precommit` was not run in this lane (a lane may not run it): the recorded run is green on 2026-12-29 on tree d71db2f435ec, which holds this change. No `mix prepush`: the owner removed it as a condition on 10.12.2026, it runs on the server after a landing.
