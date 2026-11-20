# SCR-004: an orchestrator's local lanes report no state

Status: accepted

Recommended: accept option (a); the ingest derives one state per lane,
and a per-gate median, from an orchestrator's forwarded gate events.

## Trigger

Signature: spec gap
Criterion: `monitoring-console/FR-001/S3`; `observability/FR-022`
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

`observability/FR-022` makes a loop host report its running work as
state. `monitoring-console/FR-001/S3` shows an orchestrator group on a
developer Mac.

## Why the loop cannot satisfy it

A Mac running an orchestrator and its local lanes runs no loop, so no
reporter writes state there. Its agent forwards only the gate events of
the shared `.git/gatehouse/events.jsonl` (`gate_step`, `gate_run`,
`task_landed`, actor `orchestrator`, `lane` set to the branch). The
console reads state only, so the owner saw no lane on 2026-11-20 while
several ran.

## Fault layer

Spec

## Proposed replacement

(a) `observability/FR-022` adds: for a source whose events carry actor
`orchestrator`, the ingest derives one state per lane under
`lane.run/<source>/<repo>/<lane>` (the running gate and its start while
a gate runs; idle with the last result after it ends; closed on
`task_landed`; the main branch skipped), and per gate the median wall
time of its last 5 passed runs on that source under
`gate.median/<source>/<gate>`. `monitoring-console/FR-001` shows each
lane under the orchestrator group, with the expected end from that
median, and hides a lane idle for 2 hours.

(b) Run a state reporter on every orchestrator machine. Rejected for
now: the machine agent of `keep-events-as-rows-with-one-agent-per-machine`
task 4.1 is the one process there, and the events already hold what the
lanes need.

## Behavior change?

**YES**

The Overview and Machines show an orchestrator's lanes. A lane coding
with no gate running reads idle with its last result.

## Blast radius

contained
Capabilities affected: observability, monitoring-console

## Downstream regeneration required

- [x] specs/observability/spec.md, `FR-022` and S6
- [x] specs/monitoring-console/spec.md, `FR-001/S6`
- [x] `Lagrange.Observability.Lanes`, called by the ingest; `LagrangeConsole.Work` reads `lane.run` and `gate.median`

## Alternatives considered

- Lane start and end events from `mix gatehouse.lane.new` and
  `mix lagrange.land`: a later step; the gate events are enough to show
  a lane while it gates.

## Decision

Accepted, option (a).

By: person (orchestrator, standing permissions 12 and 13)
Date: 2026-11-20
Rationale: the owner asked to see the orchestrator's local lanes; the forwarded gate events already carry each lane.
