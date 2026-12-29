# SCR-001: a timer whose pass still runs reads as missed

Status: accepted

Recommended: accept the addition: a missed timer whose pass still runs is reported as slow, with no request for a restart.

## Trigger

Signature: omission
Criterion: `coding-loop/FR-1616/S5`
Iterations affected: 0 (found on the loop host, 2026-12-28)
Cost to date on this criterion: $0.00

## Current text

> elapse), `timer:SCOPE:ID`, read from the collector's `timers-SCOPE.txt`.

## Why the loop cannot satisfy it

A pass longer than its period keeps its timer from elapsing. The finding calls
that timer missed and asks for a restart, which helps nothing: the steward's
timer on the loop host was reported so on each of its 16-minute passes.

## Fault layer

Spec

The state of the pass is not part of the finding.

## Proposed replacement

In `coding-loop/FR-1616`, after "read from the collector's `timers-SCOPE.txt`":

> ; a timer in the substate `running` is one whose pass still runs, and its
> finding SHALL say so and ask for no restart.

Add the scenario:

> #### Scenario: a timer whose pass still runs {#coding-loop/FR-1616/S6}
> - **GIVEN** `lagrange-steward.timer` with `OnUnitActiveUSec=5min`, last triggered at 09:00, in the substate `running`
> - **WHEN** the health pass runs at 09:11
> - **THEN** the finding `timer:system:lagrange-steward.timer` says the pass started at 09:00 still runs, slower than its period, and asks for the journal, not a restart

## Behavior change?

**YES**

The finding keeps its key and names the cause and the next step rightly.

## Blast radius

isolated
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)

## Alternatives considered

- No finding while the pass runs. Rejected: a pass that hangs would never be
  reported.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: A running pass is slow, not missed; a restart helps nothing.
