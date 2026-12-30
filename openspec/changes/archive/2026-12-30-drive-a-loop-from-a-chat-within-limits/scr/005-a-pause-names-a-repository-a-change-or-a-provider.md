# SCR-005: `coding-loop/FR-011` pauses one loop by its id or every loop with `--all`, and main pauses a repository, a change or a provider

Status: accepted

Covers: contract.yaml#coding-loop/FR-011/S1
Covers: contract.yaml#coding-loop/FR-011/S2
Covers: contract.yaml#coding-loop/FR-011/S3

Recommended: accept; the targets become the ones main has, and S1 to S3 point at the requirements that state them.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-011`, `coding-loop/FR-011/S1`, `S2`, `S3` (task 2.2)
Iterations affected: none; found while closing the change on 2026-12-30

## Current text

> `mix lagrange.loop pause` and `resume` SHALL take `LOOP` or `--all` [...]
> A paused loop SHALL stay running in `status`, keep its runs, worktrees
> and coder sessions, and go on where it stopped without `--from`.

## Why the loop cannot satisfy it

Two archived requirements decide it otherwise. `coding-loop/FR-12296`: a
pause of the whole loop holds every start of an agent, a process that
runs at the moment of the pause ends by itself, and a loop a person
starts by command is not refused. `coding-loop/FR-436`: `pause --change`
stops the change's live loop as `stop --release` does and holds the
change, so no loop stays live and paused. A live loop runs one line of
changes, so a pause of one loop is a pause of its change.

## Fault layer

Spec

## Proposed replacement

> A hold SHALL name its target (`all` for one repository, a change, a
> provider, or a target another requirement names), its reason, who or
> what set it and when, and what lifts it: a `resume`, a time, or an
> event. `status` SHALL list every hold. `mix lagrange.loop pause` SHALL
> hold every start of an agent the watch makes (`coding-loop/FR-12296`),
> `--change NAME` one change (`coding-loop/FR-436`), and `--provider` one
> credential. Pausing twice and resuming what runs SHALL change nothing.
> `resume` SHALL refuse an agent actor.

S4 stays and is proven by `pause_test.exs`. S1 and S2 go, stated by
`coding-loop/FR-12296/S1` and `S4`. S3 goes: a hold is per repository, and
one person pauses two products with two commands.

## Behavior change?

**NO**

`resume` with `GATEHOUSE_ACTOR=agent` is refused since this change's S4
landed, as the current text already asks.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] contract.yaml (rows of S1, S2, S3)
- [x] tasks.md (task 2.2)

## Alternatives considered

- Add `pause LOOP`, which keeps the process alive between steps. Rejected:
  a paused process holds its claim, worktree and memory for as long as the
  pause lasts, and `pause --change` with `resume --change` gives the person
  the same result.

## Decision

By: orchestrator
Date: 2026-12-30
Rationale: Accepted under grants 1 and 13: the targets are those main has, by two archived requirements; an agent still cannot resume.
