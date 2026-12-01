# SCR-002: task 3.1 lists the rule in `.gatehouse.exs`, a path a lane cannot write

Status: accepted

Recommended: the orchestrator adds the one line `Ops.Gates.SourceRules.PlatformLaws,` after `Ops.Gates.SourceRules.ServicePins,` in `.gatehouse.exs` `source_rules: [modules: ...]` in a person commit; the rule module, its tests and the usage rule are already in the lane.

## Trigger

Signature: environment
Criterion: testing/FR-1637 ("run with the other source rules on every diff")
Iterations affected: 1
Cost to date on this criterion: 0

## Current text

> list it in `.gatehouse.exs` `source_rules: [modules: ...]` (task 3.1)

## Why the loop cannot satisfy it

The lane's hook denies every command that names `.gatehouse.exs` (protected path). The rule is therefore written and tested (the tests call the module directly), but is not yet in the gate's module list.

## Fault layer

Task

## Proposed replacement

The task text stays; the line is added by a person.

## Behavior change?

**NO**

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] .gatehouse.exs (one line)

## Alternatives considered

- Edit the file through the editor tools. Not attempted: the protection is the point.

## Decision

By: person (standing permission 13, orchestrator for Lagrange dev2)
Date: 2026-12-01
Rationale: accepted as recommended. The orchestrator listed `Ops.Gates.SourceRules.PlatformLaws` after `ServicePins` in `.gatehouse.exs` in the person commit that accepts these SCRs; `mix gatehouse.step source_rules` then reported 98 rules holding, with one advisory line for `lagrange_loop`'s stated reason.
