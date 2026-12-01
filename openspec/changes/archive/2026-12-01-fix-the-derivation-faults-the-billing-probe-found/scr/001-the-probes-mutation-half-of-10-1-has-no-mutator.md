# SCR-001: task 10.1 asks for mutant kills that no mutator in the repository can produce

Status: accepted

Recommended: keep the derived-suite half of 10.1 as the measurement this change owes, and leave the mutant-kill comparison to the change that brings DSL mutation; behaviour NO.

Covers: openspec/changes/fix-the-derivation-faults-the-billing-probe-found/tasks.md#10.1

## Trigger

Signature: not doable as written
Criterion: task 10.1
Iterations affected: 1 (found while implementing task 10.1 in lane kitfix-1201)
Cost to date on this criterion: $0.00

## Current text

> Run billing's derived suite five times and the probe's mutation over the same five billing files, and add a row to `docs/agents/measurements.md` with `MEASURED <date>`: derived examples, passes per run, distinct failures by cause, and mutants killed by the derived set, the hand suite and both. Verify the derived set kills at least 34 of the 134 mutants and that no failure is one of the 27 kit faults of design.md, Evidence.

## Why the loop cannot satisfy it

The 134 mutants came from the probe of design.md, Evidence, which mutated the Ash DSL of five billing resources with scaffolding that stays on the owner's Mac. `mix gatehouse.mutate --dry-run` over the same files plans 3 mutants, because it mutates Elixir code and not DSL declarations. No tool in the repository reproduces the probe's 134, so the kill counts cannot be measured or compared.

## Fault layer

Task

## Proposed replacement

> Run billing's derived suite five times and add a row to `docs/agents/measurements.md` with `MEASURED <date>`: derived examples, passes per run and distinct failures by cause. Verify no failure is one of the 27 kit faults of design.md, Evidence.

## Behavior change?

NO: a measurement task loses its mutation half; no requirement, scenario or code changes.

## Blast radius

local
Capabilities affected: none

## Downstream regeneration required

- [x] tasks.md (task 10.1)
- [x] none of specs/, contract.yaml

## Alternatives considered

- Add DSL mutation to `mix gatehouse.mutate` inside this change. Rejected: it is a new tool surface outside this change's contract, and `run-mutation-testing-on-demand-and-weekly` owns the mutator.

## Decision

By: person (standing permission 13, orchestrator review of lane kitfix-1201)
Date: 2026-12-01
Rationale: the replacement keeps the measurement that shows the kit faults are gone and drops only the part no repository tool can produce; the mutation comparison returns when the mutator covers DSL declarations.
