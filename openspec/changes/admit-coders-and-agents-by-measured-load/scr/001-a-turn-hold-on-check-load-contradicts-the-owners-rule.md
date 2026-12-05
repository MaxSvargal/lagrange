# SCR-001: A coder turn hold on check load contradicts the owner's rule

Status: accepted

Recommended: drop `coding-loop/FR-618` and its measurement task 4.1.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-618`
Iterations affected: task 1.1 (held on an owner decision since base e52f093339)
Cost to date on this criterion: not measured

## Current text

> Before a new turn takes a slot on a machine that runs turns already, the
> loop SHALL compare the seat's five-minute load with the seat's ceiling
> [...] While `over/2` names a reason, no new turn SHALL start

## Why the loop cannot satisfy it

Base commit e52f093339 ("Hold a coding turn on swap growth alone, never on
check load") removed the load hold FR-618 extends, on the owner's rule that
checks never block coding (repeated in chat, last on 2026-12-04, translated:
"checks must not block coding; zero idle"). On the loop host the checks make
the load, so a turn hold on the seat's load makes coders wait on checks.
Building FR-618 would reinstate what the owner had removed.

## Fault layer

Spec

The requirement contradicts a later owner decision the base already carries.

## Proposed replacement

a) Drop `coding-loop/FR-618` (spec delta `loop-resources`, its three
   scenarios in `contract.yaml`, task 1.1) and task 4.1, which measures
   1.1. The room check (`testing/FR-1433`) and the orchestrator spawn rule
   (`coding-loop/FR-619`) stay.
b) Reinstate the load hold e52f093339 removed and build FR-618 on it.

## Behavior change?

**YES**

No turn hold on load is added; the loop keeps the swap-growth hold of
e52f093339. Decided by the orchestrator as the person under standing grant
13 (`~/.claude/standing-permissions.md`), taking the recommended answer.

## Blast radius

coupled
Capabilities affected: loop-resources

## Decision

By: orchestrator as the person (standing grant 13)
Date: 2026-12-05
Option: (a)
Rationale: the base already holds a turn on swap growth alone (e52f093339), on the owner's rule that checks never block coding; FR-618 would undo it. Applied to the change's spec delta, contract, tasks, proposal and design.
