## Why

The owner asked on 2026-11-18 for one view of the platform, the coding
loop and its tasks, OpenSpec, and every connected machine with the work
it runs and its load. The owner also decided how it is built
(translated from Russian; the repository holds English only):

> Lagrange should give all the information headless first, as an
> extension or module of the platform, hardware included, and hand it
> to a LiveView app. Grafana and Prometheus look heavy for now; we can
> cover all of it ourselves. Hardware sources can be third-party
> connected hosts, such as servers and other orchestrators on other
> developers' machines.

Today each machine fact has its own reader and no store: the gate
seat reads `/proc/loadavg` or `sysctl vm.loadavg` for admission
(`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:62`), the gate slot
reads free memory from `vm_stat` or `MemAvailable`
(`packages/gatehouse/priv/mix/gate_slot.exs`), the host alerting script
checks host rows every minute (`roles/alerting/files/product-alert`),
and the loop's `presences` name a host and a pid. None of it is kept
over time, none of it reaches the platform from a machine the platform
does not run on, and "a machine" means three different things.

## What Changes

- **One record shape** (`observability/FR-023`). Every record is a
  metric (a number sampled on an interval), an event (a fact that
  happened, append-only) or a state (what is true now). Each carries
  the same dimensions: `source`, `repo`, `person`, `account`,
  `change`, `task` and `lane`, unknown values null. Metric names follow
  the OpenTelemetry semantic conventions for hosts, processes and
  databases (`system.cpu.utilization`, `system.filesystem.usage`) and
  `lagrange.*` for the platform's own; units are UCUM. Events take the
  envelope of `record-agent-work-in-one-event-shape` unchanged.
- **Every known machine is a source, and its token only writes**
  (`observability/FR-024`). The platform already knows its machines:
  converge enrolls each host it installs (a server, a loop host, a gate
  seat), and an orchestrator's machine is enrolled when it connects to a
  loop host. No person enrolls anything; the write-only token travels
  with that step and is never shown. A source is
  `offline` after three missed intervals, derived from its last
  receipt.
- **One ingest, OTLP over HTTP** (`observability/FR-015`). The
  platform accepts OpenTelemetry metrics and logs as JSON from an
  enrolled source. A batch is idempotent by source and sequence. An
  attribute outside the allowlist, or a free-text body, is dropped and
  counted, never a reason to refuse the batch.
- **One agent per machine** (`observability/FR-016`).
  `mix lagrange.observe.agent` samples the host (CPU, load per core,
  memory, the configured filesystems, the BEAM run queue) on Linux and
  macOS, forwards the rows of the repository's
  `gatehouse/events.jsonl`, buffers while the platform is unreachable
  and sends oldest first. A machine without Elixir sends the same with
  any OTLP sender, such as the OpenTelemetry Collector's `hostmetrics`
  receiver.

## Non-Goals

- Where records are kept, for how long, and how a range is read:
  `keep-machine-records-in-day-partitions-and-rollups`.
- The pages that show them: `watch-the-platform-from-a-console-app`.
- Traces. The platform already exports spans (`observability/FR-001`,
  `FR-004`); this change adds no span and no trace receiver.
- Grafana, Prometheus or any other server service. The ingest speaks
  OTLP so that one could read the same data later; none is installed.
- The loop's own store. Loops, task runs, holds and items stay in
  `Lagrange.Loop.Repo`; the console reads them there.
- Weekly figures, targets and attribution:
  `report-cost-speed-and-quality-each-week`.

## Metric

- Machines whose load, memory and disk the platform keeps over time:
  0 today; target every enrolled source, the dev server and the
  developer Mac first.
- Notions of "a machine" with their own identity: 3 today (loop
  `presences`, the gate seat, the host inventory); target 1.
- Batches refused for an unknown attribute or a text body: target 0;
  such content is dropped and counted.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `observability`: adds `observability/FR-023` to `FR-016`.

## Impact

- `packages/lagrange_observability`: the source resource, the ingest
  plug contributed through `Lagrange.Extension.routes/0`, the OTLP JSON
  decoder, the agent's sampler and forwarder, `mix
  lagrange.observe.agent`.
- `packages/lagrange_host`: the `alerting` role gains an agent unit
  (`lagrange-observe.service`) beside `product-watch`.
- `packages/gatehouse`: none. The agent reads its events file; no code
  dependency on gatehouse.

## Consumers

- Lagrange's own loop host and seat: `packages/gatehouse/lib/gatehouse/heavy_run/seat.ex` reads load for admission today and keeps nothing; the dev server and the developer Mac become the first two sources.
- RESHER: its loop host on the same server, and its operators' workstations, report through the same agent and token.

Cost: one Ash resource, one plug, one decoder, one agent task and its sampler.
Escape hatch: a product mounts no ingest route and converges no agent; any OTLP sender can stand in for the agent.
