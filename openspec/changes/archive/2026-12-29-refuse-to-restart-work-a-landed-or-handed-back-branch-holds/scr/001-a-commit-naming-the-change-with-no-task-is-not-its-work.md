# SCR-001: coding-loop/FR-10011 counts a commit that only names a change as carrying it

Status: accepted

Recommended: accept; drop the no-task arm, as `coding-loop/FR-10024` of `count-only-agent-work-in-gaming-and-carried-refusals` states.

<!-- Written by the agent of lane lgrefuse-1214, which found the problem in the RESHER loop's refused starts. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-10011`
Iterations affected: 2 (RESHER loops 0e445ae7 and e10e9a5b, 2026-12-14)
Cost to date on this criterion: $0.00

## Current text

> or names CHANGE in a `Change:` trailer with no `Task:` trailer while no task of CHANGE is ticked on `main`

## Why the loop cannot satisfy it

A commit that names a change with no task is not that change's work. RESHER's f40dd4193fc7 "Roadmap: service billing
goldens move from 233 to 234" (`docs/roadmap.md` only) and 01a40b467bb8 "Apply mix format to files that landed
unformatted on main" (whitespace only) carry `Change: 233-...` and `Change: 214-...`, and both changes have no task
ticked, so `mix lagrange.loop run` refused each start as "carried already" (evidence-carried-0e445ae7.txt,
evidence-carried-e10e9a5b.txt). The change can never start: ticking a task of it to pass would be a false record.

## Fault layer

Spec

The code does what the text says; the text counts a mention as work.

## Proposed replacement

> or by a commit on `origin/main` that changes a path outside `openspec/`, names CHANGE in its `Change:` trailer and names in a `Task:` trailer a task of CHANGE that `main`'s `tasks.md` leaves open, unless `main`'s `tasks.md` names that commit in a `Progress: SHA` line (a part of an open task, not its whole).

## Behavior change?

**YES**

A landed commit with a `Change:` trailer and no `Task:` trailer no longer refuses `mix gatehouse.lane.new --change`
or `mix lagrange.loop run`. Hand-back branches are judged as before.

## Blast radius

contained
Capabilities affected: coding-loop

## Decision

By: orchestrator as the person (standing grant 12)
Date: 2026-12-29
Rationale: `Gatehouse.OpenSpec.Carried` already judges a landed commit by its `Task:` trailer alone (`coding-loop/FR-10024`, checked in `carried_test.exs`); a commit that only names a change is not its work.
