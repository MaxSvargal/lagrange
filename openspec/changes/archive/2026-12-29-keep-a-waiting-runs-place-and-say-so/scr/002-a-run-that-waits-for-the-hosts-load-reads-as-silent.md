# SCR-002: a run that waits for the host's load reads as silent

Status: accepted

Recommended: accept the addition: `coding-loop/FR-12303` covers the wait for the load of the host, with one item for all such runs.

## Trigger

Signature: omission
Criterion: `coding-loop/FR-12303/S2`
Iterations affected: 0 (found on the loop host, 2026-12-28)
Cost to date on this criterion: $0.00

## Current text

> a loop that waits for a check seat is named as waiting

## Why the loop cannot satisfy it

The requirement names one wait, the one for a check seat. A run in the load
wait records nothing while it waits, so past the silence bound the watch opens
a `silent` item for each such run. One busy hour of the host gave one item per
run, none of which anybody could act on.

## Fault layer

Spec

The load wait is the same kind of wait and is not named.

## Proposed replacement

Add to `coding-loop/FR-12303`:

> A run that waits for the host's load, for a turn or for the second run of a
> load-red gate, SHALL record a `turn_waiting` event of source `load`. The
> loops whose last event is such a wait, older than the silence bound, while a
> `load:` hold stands SHALL share one `load_wait` item for the orchestrator
> that names the runs and the host's figures, revised as they change, and SHALL
> open no `silent` item.

Add the scenario:

> #### Scenario: the runs that wait for the host's room share one item {#coding-loop/FR-12303/S5}
> - **GIVEN** two live loops whose last event is a wait for the host's load, 62 minutes old, and a `load:` hold that reads `load 44 over 32 cores`
> - **WHEN** the watch ticks, ticks again after one of them recorded a turn, and again once the hold is lifted
> - **THEN** the first tick opens one `load_wait` item that names both runs and the figures, the second leaves it naming the other run alone, and the third closes it and names that run as silent

## Behavior change?

**YES**

The orchestrator sees one item with the figures of the host in place of one
`silent` item per run.

## Blast radius

isolated
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)

## Alternatives considered

- Leave a waiting run out of every item. Rejected: a wait of hours is worth one
  line to the orchestrator.
- One item per run with another kind. Rejected: the cause is one, the host.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: One item with the figures replaces one item per waiting run.
