## Why

The owner asked on 2026-11-24 to close the console's gaps, where many
figures are not connected to the data behind them. The console shows
what runs on each machine, what lands and what deploys, but four of its
run figures have no writer or reach it from one place only:

- No code writes `gate.run` or `deploy.run`. The Metrics catalog says
  so (`apps/lagrange_console/lib/lagrange_console/catalog.ex:17`,
  `apps/lagrange_console/lib/lagrange_console/catalog.ex:26`), and SCR-002
  of `watch-the-platform-from-a-console-app` left the box "the gate
  runner, the orchestrator hooks, the heavy-run seat and the deployer
  report their runs" unticked, with no task in any change. A deploy
  writes a log file only (`packages/lagrange_host/lib/lagrange_host/deploy.ex:11`).
  The model reads both kinds (`apps/lagrange_console/lib/lagrange_console/work.ex:15`,
  `apps/lagrange_console/lib/lagrange_console/work.ex:17`), so a running gate
  of the loop and every deploy are absent from Overview and Machines.
- The Overview's Deploys panel is a fixed `not collected`
  (`apps/lagrange_console/lib/lagrange_console_web/live/overview_live.ex:214`).
- `agent.run` is written by the loop's state reporter from files the
  plugin's subagent hook keeps
  (`packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex:319`,
  `packages/gatehouse_openspec/priv/claude_plugin/scripts/agent-run.sh:18`).
  On the loop host on 2026-11-24 neither loop checkout had that
  directory and no `agent.run` subject was reported. An orchestrator
  machine runs no state reporter, so its subagents can never show.
- The land queue's "Cheap checks" and "Recent" columns are fixed
  `not collected` (`apps/lagrange_console/lib/lagrange_console_web/components/parts.ex:311`,
  `apps/lagrange_console/lib/lagrange_console_web/components/parts.ex:314`).
  A `land.entry` closes as the bare value `closed`, so the outcome of
  a landing is lost.
- The catalog marks `agent.run` and `seat.run` "not reported yet"
  (`apps/lagrange_console/lib/lagrange_console/catalog.ex:18`,
  `apps/lagrange_console/lib/lagrange_console/catalog.ex:19`) although
  the reporter writes both (`packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex:402`).
  It leaves out `lane.run`, `gate.median`, `task_landed`, `agent_usage`
  and `lane_setup`, which the pages read, and it counts a state figure
  from the subjects that exist now
  (`apps/lagrange_console/lib/lagrange_console/catalog.ex:58`), not from
  the records in the range.

## What Changes

- **The gate runner reports its running runs** (`observability/FR-039`):
  a run keeps a file under the checkout's `gatehouse/gate-runs/` while
  it runs, and the loop's state reporter sends it as `gate.run/<id>`.
- **Every subagent is a run** (`observability/FR-040`): the loop runner
  keeps the subagent files from its own turn stream, and the subagent
  hook also appends `agent_run` events, from which the ingest derives
  `agent.run` for a machine without a loop, as it derives `lane.run`.
- **Every deploy is a run** (`observability/FR-041`): `mix host.deploy`
  appends `deploy_run` events at its start and end, and the ingest
  derives `deploy.run/<target>` with the outcome.
- **A landing keeps its outcome** (`observability/FR-042`): a
  `land.entry` closes with `landed`, `failed` or `waiting`, its step and
  its finding.
- **Overview shows the last deploy per target** (`monitoring-console/FR-021`).
- **The land queue shows the landing entry's steps and the recent
  outcomes** (`monitoring-console/FR-022`).
- **Metrics names each figure's real writer** (`monitoring-console/FR-023`)
  and counts a state figure from its changes in the range.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `observability`: adds `observability/FR-039` to `FR-042`.
- `monitoring-console`: adds `monitoring-console/FR-021` to `FR-023`
  (the capability is added by `watch-the-platform-from-a-console-app`).

## Impact

- `packages/gatehouse`: the gate runner keeps a running file.
- `packages/lagrange_loop`: the runner keeps subagent files; the state
  reporter sends `gate.run` and the land outcome.
- `packages/gatehouse_openspec`: the subagent hook appends `agent_run`.
- `packages/lagrange_host`: `mix host.deploy` appends `deploy_run`.
- `packages/lagrange_observability`: the ingest derives `agent.run` and
  `deploy.run` beside `lane.run`.
- `apps/lagrange_console`: Overview, the land queue part and Metrics.

## Non-Goals

- Forwarding more than one events file per machine and the machine
  agent's unit: `keep-events-as-rows-with-one-agent-per-machine` tasks
  2.1 and 4.1, and `report-every-machine-in-one-shape` task 3.2.
- Machine, gate step and Delivery figures:
  `show-every-machine-gate-and-delivery-figure-from-its-source`.
- Product node pages: `watch-the-products-running-on-the-platform`.
- Any action from the console.

## Metric

- Run kinds the catalog marks "not reported yet": from 4 to 0.
- Fixed `not collected` panels on Overview and the land queue: from 3 to 0.

## Consumers

- Lagrange's own loop and orchestrator (`packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex`): the loop host reports gate runs,
  subagents and landings; the orchestrator machine reports subagents
  and deploys through its events.
- RESHER: its loop on the same host runs the same reporter and gate
  runner, and its deploys go through `mix host.deploy`.

Cost: one running file per gate run, two event kinds, one ingest module,
three console parts.
Escape hatch: a reader ignores the new kinds; a page with no record shows
an empty state that names why.
