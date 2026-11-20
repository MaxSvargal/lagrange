# SCR-002: running gate runs, subagents, seat runs and deploys are not reported as state

Status: accepted

Recommended: accept option (a); report each running run as a state
subject, and key `seat.median` and `loop.slots` by host.

## Trigger

Signature: spec gap
Criterion: `monitoring-console/FR-001`, `FR-008`, `FR-010/S2`; `observability/FR-022`; design D3
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

`observability/FR-022`: "per running task run ... Its gate runs SHALL
keep arriving as events through the forwarded event log."

Design D3 derives the running gate runs and subagents from `gate_step`
and `agent_usage` events.

## Why the loop cannot satisfy it

A `gate_step` or `agent_usage` event is written when the step or the
subagent ends, so the event log never says what runs now. The Overview
must show the gate runs, subagents, seat runs and deploys running now
with their expected ends (`FR-001`, `FR-008`), and the seat's runs per
project (`FR-010/S2`). Only task runs are reported as running.

Two subjects of `FR-022` are also global: `seat.median/<kind>` and
`loop.slots/<repo>` carry no host, and a state subject is unique per
kind and key, so two loop hosts overwrite each other's medians and slots.

## Fault layer

Spec

## Proposed replacement

(a) `observability/FR-022` adds: "per running gate run, subagent, heavy
seat run and deploy, one state record with its repository, its kind, its
start and, for a subagent, its orchestrator session, closed when it
ends", under the subjects `gate.run/<id>`, `agent.run/<id>`,
`seat.run/<id>` and `deploy.run/<id>`; and `seat.median/<host>/<kind>`
and `loop.slots/<host>/<repo>`.

(b) Keep events only: the console shows these runs after they end, and
`FR-001` and `FR-008` drop "running now" for them.

## Behavior change?

**YES**

Hosts report four more running-work subjects; the console already reads
them (`LagrangeConsole.Work`) and shows them once reported.

## Blast radius

contained
Capabilities affected: observability, monitoring-console

## Downstream regeneration required

- [ ] specs/observability/spec.md, `FR-022`
- [ ] the gate runner, the orchestrator hooks, the heavy-run seat and the deployer report their runs
- [x] console reads the subjects (`apps/lagrange_console/lib/lagrange_console/work.ex`), tested with reported fixtures

## Alternatives considered

- Start events for gate steps and subagents: rejected, the event log is
  forwarded in batches and a start without its end cannot be closed
  when a run dies.

## Decision

Accepted, option (a).

By: person (orchestrator, standing permissions 12 and 13)
Date: 2026-11-19
Rationale: the loop host reports running work as state (observability/FR-022 S4), so the console reads it without replaying events.
