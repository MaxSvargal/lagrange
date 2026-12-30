# SCR-003: `coding-loop/FR-008` asks for `run --detach` and a stop between steps, and main starts a unit and stops it at once

Status: accepted

Covers: contract.yaml#coding-loop/FR-008/S1
Covers: contract.yaml#coding-loop/FR-008/S2

Recommended: accept; the text follows `run --unit` and `stop --loop`, which other requirements already state and test.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-008`, `coding-loop/FR-008/S1`, `coding-loop/FR-008/S2` (task 1.1)
Iterations affected: none; found while closing the change on 2026-12-30

## Current text

> `mix lagrange.loop run --detach` SHALL start the loop as a process that
> does not end with the terminal [...] and `mix lagrange.loop stop LOOP`
> SHALL end it after the step in progress, leaving every task run
> resumable with `--from`.

## Why the loop cannot satisfy it

`mix lagrange.loop run CHANGE --unit` starts the loop as a transient unit
of the init system (`coding-loop/FR-662`, `coding-loop/FR-262`) and the
watch starts every loop the same way, so `--detach` would be a second
name for one act. `stop --loop ID` is archived as `coding-loop/FR-395`:
it stops the unit at once, keeps the worktree and each commit, and
finishes the run `parked`. An archived requirement and
`coding-loop/FR-008/S2` ("the turn and its check complete") cannot both
hold for one command.

## Fault layer

Spec

## Proposed replacement

> `mix lagrange.loop run CHANGE --unit` SHALL start the loop as a unit
> that does not end with the terminal or the SSH connection that started
> it (`coding-loop/FR-662`), print its name and return. `status` SHALL
> show the loop as running. `mix lagrange.loop stop --loop ID` SHALL end
> it as `coding-loop/FR-395` states. The loop, its worktrees, its
> database and its coder SHALL all be on one machine.

S1 keeps its text with `--unit` for `--detach`. S2 goes: its successor is
`coding-loop/FR-395/S1`. A stop that lets the turn end is
`pause` (`coding-loop/FR-12296`), which starts nothing after it.

## Behavior change?

**NO**

Main behaves this way; only the text moves.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] contract.yaml (S1's test, S2's row)
- [x] tasks.md (task 1.1)

## Alternatives considered

- Add `--detach` as an alias and a `stop` that waits for the turn. Rejected:
  two commands for one act, and a stop that waits up to a whole turn is
  what `coding-loop/FR-395` was written to avoid.

## Decision

By: orchestrator
Date: 2026-12-30
Rationale: Accepted under grants 1 and 13: the text follows `run --unit` and `stop --loop`, which archived requirements state and tests prove.
