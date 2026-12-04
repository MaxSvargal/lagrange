## Why

The owner asked on 2026-11-24 to close the console's gaps, where many
figures are not connected to the data behind them. On the Machines,
Gates, Delivery and Spend pages, a figure reads `not collected` for one
of three reasons the page does not tell apart: nothing writes it, the
writer and the reader name it differently, or no record arrived.

- Nothing writes it. The machine agent samples CPU, load, memory, disk
  and the run queue only
  (`packages/lagrange_observability/lib/lagrange/observability/agent/sampler.ex:55`,
  `packages/lagrange_observability/lib/lagrange/observability/agent/sampler.ex:77`),
  so the Network tile and chart the catalog lists
  (`apps/lagrange_console/lib/lagrange_console/catalog.ex:15`,
  `apps/lagrange_console/lib/lagrange_console/figures.ex:48`) never fill.
  Machines shows fixed marks for OS, RAM, uptime and agent
  (`apps/lagrange_console/lib/lagrange_console_web/live/machines_live.ex:131`
  to `:134`), CPU by mode (`apps/lagrange_console/lib/lagrange_console_web/live/machines_live.ex:169`),
  page cache (`apps/lagrange_console/lib/lagrange_console_web/live/machines_live.ex:192`),
  BEAM processes (`apps/lagrange_console/lib/lagrange_console_web/live/machines_live.ex:210`)
  and busy hours (`apps/lagrange_console/lib/lagrange_console_web/live/machines_live.ex:226`),
  though the OS type is in every batch's resource
  (`packages/lagrange_observability/lib/lagrange/observability/agent/sampler.ex:101`),
  RAM is used plus free memory, and busy hours are the hour rollups of
  CPU already kept.
- Writer and reader disagree. The Gates page's slot wait reads `wait_s`
  and its peak memory `peak_mb`
  (`packages/lagrange_observability/lib/lagrange/observability/records.ex:135`,
  `packages/lagrange_observability/lib/lagrange/observability/records.ex:137`);
  the gate runner writes `queued_ms` (`packages/gatehouse/lib/gatehouse/gates.ex:475`)
  and no `gate_step` carries a peak. In the Lagrange loop on 2026-11-24
  none of the 10989 `gate_step` records in the last 20000 events had
  either field.
- Fixed in the page. Delivery's questions and SCRs per change are the
  constant `:not_collected`
  (`apps/lagrange_console/lib/lagrange_console_web/live/delivery_live.ex:210`,
  `apps/lagrange_console/lib/lagrange_console_web/live/delivery_live.ex:357`),
  and its per-change table lacks the questions, answer time, SCRs,
  rewritten tasks, reds and tokens `monitoring-console/FR-011` names.
  Tokens by model read `agent_usage`, which only a person's
  `mix gatehouse.sessions` run writes
  (`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.sessions.ex:22`);
  the loop host had none in 7 days.
- The mark says one thing for all three: "the platform does not collect
  this figure yet" (`apps/lagrange_console/lib/lagrange_console_web/components/parts.ex:25`),
  and Spend's per-change and per-day lists show nothing at all when
  empty (`apps/lagrange_console/lib/lagrange_console_web/live/spend_live.ex:107`,
  `apps/lagrange_console/lib/lagrange_console_web/live/spend_live.ex:119`).

## What Changes

- **The machine agent samples what Machines shows** (`observability/FR-043`):
  network bytes, CPU by state, page cache, uptime and its own version.
- **A gate step carries its peak memory** (`observability/FR-044`), and
  the Gates page reads `queued_ms` as the slot wait.
- **The loop records its sessions' usage by model** (`observability/FR-045`)
  when a session ends, with no manual import.
- **A change's state carries its SCRs and rewritten tasks** (`observability/FR-046`).
- **Machines shows its facts and panels from records** (`monitoring-console/FR-024`).
- **Gates shows slot wait and peak memory** (`monitoring-console/FR-025`).
- **Delivery shows questions and SCRs per change** (`monitoring-console/FR-026`).
- **Every empty figure names why** (`monitoring-console/FR-027`): no
  writer, no record from this source, or none in the range.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `observability`: adds `observability/FR-043` to `FR-046`.
- `monitoring-console`: adds `monitoring-console/FR-024` to `FR-027`
  (the capability is added by `watch-the-platform-from-a-console-app`).

## Impact

- `packages/lagrange_observability`: the agent's sampler and resource.
- `packages/gatehouse`: `peak_mb` on `gate_step`.
- `packages/lagrange_loop`: the runner imports its ended session's usage;
  the state reporter adds SCR and rewrite counts to `openspec.change`.
- `apps/lagrange_console`: Machines, Gates, Delivery, Spend and the
  shared empty mark.

## Non-Goals

- Run, deploy and landing figures and the Metrics catalog:
  `connect-every-console-run-to-its-source`.
- Gate and Delivery windows past 7 days and the memory alarm:
  `keep-events-as-rows-with-one-agent-per-machine` tasks 1.1, 1.2, 5.2.
- Returns from the train: `record-agent-work-in-one-event-shape` task 5.4.
- A node's BEAM processes: `watch-the-products-running-on-the-platform`
  tasks 1.1 and 7.2; Machines links there or names why.
- The agent's unit on hosts: `report-every-machine-in-one-shape` task 3.2.

## Metric

- Fixed `not collected` marks on Machines and Delivery: from 10 to 0.
- `gate_step` records with a slot wait the Gates page reads: from 0 to
  every step that ran.

## Consumers

- Lagrange's own loop and orchestrator machines (`packages/lagrange_observability/lib/lagrange/observability/agent/sampler.ex`): their hosts, gate steps
  and sessions fill Machines, Gates and Delivery.
- RESHER: its loop on the same host writes the same gate steps and
  sessions, read by the same console.

Cost: five sampled figures, one event field, one import call, two state
fields, four console pages.
Escape hatch: a reader ignores new fields; a figure with no record says
why.
