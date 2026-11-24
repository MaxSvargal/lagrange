## Context

The console's Machines, Gates, Delivery and Spend pages read metrics
from the machine agent, `gate_step` events, `agent_usage` events and
loop states. Several figures have no writer, a name the writer does not
use, or a constant in the page, and one shared mark hides which.

## Goals / Non-Goals

Goals: each figure on these pages reads a record that a named writer
produces on the machine where it happens, and an empty figure says
which of the three reasons holds.

Non-goals: see the proposal.

## Decisions

D1. The sampler adds `system.network.io` (bytes per direction, from
`/proc/net/dev` on Linux and `netstat -ib` on macOS), CPU busy per
`system.cpu.state` from `:cpu_sup.util([:detailed])`, `system.memory.usage`
with state `cached` and `buffered` from `:memsup`, `system.uptime`, and
`service.version` in the resource. RAM is used plus free at one time;
OS is the resource's `os.type`. Rejected: a second sampler process.

D2. Busy hours are read from the CPU's hour rollups of the last 28 days,
as the mean per weekday and hour, with no new record.

D3. The Gates page reads the slot wait from `queued_ms` in the database
summary, converted to seconds. The gate runner already measures a
step's peak; it writes it as `peak_mb` in the step's event. Rejected:
renaming the field on the writer, which other readers of `queued_ms`
(the Delivery metrics) use.

D4. When a loop session ends, the runner calls the same import as
`mix gatehouse.sessions` for that one session, so `agent_usage` arrives
with the turn's other events.

D5. The `openspec.change` value carries `scrs` (files under the change's
`scr/`) and `rewritten` (task lines rewritten after start, as
`verification/FR-1353` counts them). Questions per change are the
`loop.ask` changes of that change in the range, and their answer time
the same history the Waiting page reads.

D6. `Parts.miss` takes a reason: `:no_writer`, `:not_from_source` or
`:none_in_range`, each with its own words; no bare mark is left. A page
test fails on a bare mark.

## Evidence

MEASURED 2026-11-24 on the loop host (130.17.17.61), read-only. The
console database refused dev2 (no CONNECT privilege on
`lagrange_console_staging`), so the rows come from the loop checkouts'
events read as dev1 and from the code. No observe agent runs on the
host, so these records do not reach the console from it today
(`report-every-machine-in-one-shape` task 3.2).

| Page | Panel | Source | Writer | Status | Covering change |
|---|---|---|---|---|---|
| Overview, Machines | Network tile and chart | metric `system.network.io` | none; sampler has no network | never filled | this change, 1.1, 2.1 |
| Machines | facts OS, RAM, uptime, agent | resource `os.type`; memory; none; none | sampler resource and memory; no uptime or version | fixed marks | this change, 1.1, 2.1 |
| Machines | CPU busy by mode | metric `system.cpu.utilization` by state | none | fixed mark | this change, 1.1, 2.1 |
| Machines | Page cache | metric `system.memory.usage` state `cached` | none | fixed mark | this change, 1.1, 2.1 |
| Machines | Busy hours, 4 weeks | CPU hour rollups | rollup fold | data kept, never read | this change, 2.1 |
| Machines | BEAM processes | node gauges (`observability/FR-033`) | not built | fixed mark | `watch-the-products-running-on-the-platform` 1.1, 7.2; empty state here, 2.4 |
| Machines | memory alarm | metric `system.memory.alarm` | not built | none | `keep-events-as-rows-with-one-agent-per-machine` 2.5, 5.2 |
| Gates | Slot wait p50 | `gate_step` `wait_s` | gate runner writes `queued_ms` | 0 of 10989 steps readable; 3320 carry `queued_ms` | this change, 2.2 |
| Gates | Peak memory | `gate_step` `peak_mb` | measured, not written to the event | 0 of 10989 | this change, 1.2, 2.2 |
| Gates | CPU | `gate_step` `cpu_s` | gate runner (`testing/FR-1388`) | 2292 of 10989 carry it | covered |
| Gates, Delivery | windows past 7 days | raw batches | ingest | 7-day raw retention | `keep-events-as-rows-with-one-agent-per-machine` 1.1, 1.2 |
| Delivery | Questions per change | `loop.ask` history | loop state reporter | constant `:not_collected` | this change, 2.3 |
| Delivery | SCRs per change, rewritten tasks | `openspec.change` | reporter has no such field | constant `:not_collected` | this change, 1.4, 2.3 |
| Delivery | per-change columns of FR-011 | as above, reds, tokens | partly written | 5 columns of 11 | this change, 2.3 |
| Delivery | Tokens by model, tokens per task | event `agent_usage` | manual `mix gatehouse.sessions` only | 0 in 7 days | this change, 1.3 |
| Delivery | Lead time, landed per day | event `task_landed` | land and loop land step (`verification/FR-1354`) | 0 in 7 days in the files read | covered (writer); forwarding: `keep-events-as-rows-with-one-agent-per-machine` 2.1, 4.1 |
| Delivery | Lane setup | event `lane_setup` | `mix gatehouse.lane.new` (`verification/FR-1352`) | 0 in 7 days in the files read | covered (writer); forwarding as above |
| Delivery | Train returns | events `lane_started`, `land` | not built | 0 | `record-agent-work-in-one-event-shape` 5.4 |
| Spend | Fullest account, limits | state `account.limit` | loop reporter from `rate_limit_event` | 0 subjects now | covered (writer); empty words: this change, 2.4 |
| Spend | Per change, Per day | event `loop_turn` | loop runner | 717 in 7 days; empty lists show nothing | this change, 2.4 |
| all pages | the `not collected` mark | | | one text for three reasons | this change, 2.4 |

Gate step fields in the last 20000 Lagrange loop events: 7121 with
`ceiling,gate,load_max,seconds,status,step,tree`, 2292 adding `cpu_s`
and `queued_ms`, 1028 adding `queued_ms` only, 548 with
`gate,seconds,status,step,tree`. `loop_turn` data holds no model.

## Risks / Trade-offs

- `netstat -ib` output differs across macOS versions; the sampler
  sends no network figure when it cannot parse, and the page says the
  source sent none.
- Importing a session on its end adds a file read per session to the
  runner; it is the same read `mix gatehouse.sessions` does.

## Migration Plan

None: new fields and metrics; old readers ignore them.

## Open Questions

None.
