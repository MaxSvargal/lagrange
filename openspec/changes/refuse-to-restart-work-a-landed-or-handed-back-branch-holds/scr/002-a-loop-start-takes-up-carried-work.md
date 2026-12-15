# SCR-002: coding-loop/FR-10011 refuses loop starts that the loop can take up

Status: accepted

Recommended: accept; narrow the loop's part of the text, as `coding-loop/FR-10158` and `coding-loop/FR-10159` of `start-loop-runs-on-carried-work-instead-of-refusing` state.

<!-- Written by the agent of lane lgcarried-1215, which found the problem in the RESHER loop's refused starts of 2026-12-15. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-10011`
Iterations affected: 3 changes on the RESHER loop, 2026-12-15 (19, 178, 18), holding 56 dependent changes
Cost to date on this criterion: $0.00

## Current text

> `mix gatehouse.lane.new NAME --change CHANGE` and `mix lagrange.loop run CHANGE` SHALL, before they create a branch, worktree, claim or loop, refuse CHANGE when it is carried

## Why the loop cannot satisfy it

The owner's rule of 2026-12-15 is that nothing may stop an agent from starting work, and two of the carried shapes
are never cleared by anyone. A partial commit on `main` (RESHER 13651b0a8650, `Task: 5.3`) and commits carrying a
gates task still to confirm (7d1f22cda85a, 7161be6c2203, `Task: 8.2`) wait for the task's tick, which only a run on
that change makes. A hand-back that conflicts with `main` (`lane/rs18d-1214`, `lane/rsland-1214`) cannot be shipped,
so "land it" never comes either.

## Fault layer

Spec

The code does what the text says; the text refuses work the loop itself is the one to finish.

## Proposed replacement

> `mix gatehouse.lane.new NAME --change CHANGE` SHALL, before it creates a branch, worktree or claim, refuse CHANGE when it is carried; `mix lagrange.loop run CHANGE` SHALL refuse it only when a hand-back branch carrying it can land (`coding-loop/FR-10159`), and SHALL take up a landed commit carrying an open task (`coding-loop/FR-10158`) and a hand-back that conflicts with `main` (`coding-loop/FR-10159`) instead of refusing

## Behavior change?

**YES**

`mix lagrange.loop run` starts a change that a landed commit carries, naming the commit in its prompt, and starts a
change whose every hand-back conflicts with `main` from the newest hand-back. `mix gatehouse.lane.new` is unchanged.

## Blast radius

contained
Capabilities affected: coding-loop

## Decision

By: person
Date: 2026-12-15
Rationale: as recommended
