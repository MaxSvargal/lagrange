# SCR-001: a red base and a broken slot are not the task's own park

Recommended: accept the replacement below; behaviour YES.

Status: accepted
Covers: openspec/changes/probe-a-held-stream-and-skip-host-faults/specs/coding-loop/spec.md

## Trigger

Signature: repeat-gap
Criterion: `coding-loop/FR-442`, `coding-loop/FR-499`, `coding-loop/FR-031`
Iterations affected: 2 coder turns and 1 stall in loop b42073bd on dev1 on 2026-11-20 (task 1.1 of `reserve-run-units-per-product-on-a-shared-host`), and its two dependants parked
Cost to date on this criterion: 1084089 weighted tokens in that loop

## Current text

From `coding-loop/FR-442`:

> A park or a harness fault the platform attributes to the host SHALL be
> recorded with cause `host` as `coding-loop/FR-499` states, whatever the
> closing note claims. Any other park, an unconfirmed claim, a refusal, a
> stall and any other harness fault SHALL be recorded with cause `task`
> and SHALL count as the task's own;

From `coding-loop/FR-499`:

> The loop SHALL record a park or a harness fault with `cause: host`, a
> `class` of `env`, `load` or `lost`, and `fault` naming the evidence only
> on the platform's own evidence: a gate check that ended on the
> environment (`load` for the heavy queue, `env` for every other kind), a
> gate or preflight run that exited 75, a heavy-queue run the host lost
> (`lost`), a restore of a kept tree the worktree refused (`env`), or a
> host verdict row of the task's run that `coding-loop/FR-354` classifies
> `env`, `load` or `lost`.

From `coding-loop/FR-031`:

> a park on a dependency, a person, a machine or the host
> (`coding-loop/FR-499`) and a task skipped by `coding-loop/FR-235` or
> `coding-loop/FR-443` SHALL take no place in the window.

## Why the loop cannot satisfy it

`rerun-a-red-outside-the-diff-on-a-clean-build` parks a task whose red
check holds only findings outside its diff's reach and stands after a
cold rebuild (`coding-loop/FR-629`). Such a park is either the base's (the
finish gate fails on the base tree alone) or the slot's (the base is
green). Under the current text both are cause `task`: they count as the
stream's own parks and can place a breaker hold on a stream whose tasks
did nothing wrong, which is the fault this change exists to remove. A red
base is not a host fault either, so `host` cannot carry it.

## Fault layer

Spec

`coding-loop/FR-442` names no cause for a park on the base, and
`coding-loop/FR-499` lists its host evidence closed, so a new platform
evidence source needs its words.

## Proposed replacement

In `coding-loop/FR-442`, after the sentence on cause `host`:

> A park the platform attributes to a red base under `coding-loop/FR-629`
> SHALL be recorded with cause `base` and the base commit.

and the next sentence reads "Any other park, ..." unchanged.

In `coding-loop/FR-499`, the evidence list gains, before "or a host
verdict row":

> a foreign red that stood after a rebuild on a green base, or a rebuild
> that failed (`coding-loop/FR-629`, `env`, `fault` naming the slot),

In `coding-loop/FR-031`, the window sentence reads:

> a park on a dependency, a person, a machine, the host
> (`coding-loop/FR-499`) or the base (`coding-loop/FR-629`) and a task
> skipped by `coding-loop/FR-235` or `coding-loop/FR-443` SHALL take no
> place in the window.

New scenario of `coding-loop/FR-442`:

> #### Scenario: a park on a red base {#coding-loop/FR-442/S6}
> - **GIVEN** a run that parked under `coding-loop/FR-629` on base commit B whose finish gate verdict failed
> - **WHEN** the loop records the park
> - **THEN** its `verdict` event has cause `base` and names B, and the park takes no place in the breaker window

## Behavior change?

**YES**

A park on a red base gets cause `base`, and a slot fault gets cause
`host`; neither counts in the breaker window. No park that is not
produced by `coding-loop/FR-629` changes cause.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] contract.yaml (add `coding-loop/FR-442/S6` in `park_cause_test.exs`)
- [x] specs/coding-loop/spec.md (the three sentences and S6 above)
- [x] tasks.md (task 1.1 also writes FR-442/S6; `HostFault.classify/3` reads the slot-fault park)
- [x] design.md (D4's evidence table gains the slot-fault row)

## Alternatives considered

- Record a red base as cause `dependency` with `blocked_ref` naming the
  base commit. Rejected: `dependency` means a change or a task the base
  will deliver, and the orchestrator reads it so; a red base is a fault
  to fix.
- Record both as cause `host`. Rejected: a red base is a fault of main,
  not of the machine, and the host verdict reaction would act on it.
- Put the cause in `rerun-a-red-outside-the-diff-on-a-clean-build` as a
  third MODIFIED copy of `coding-loop/FR-442`. Rejected: two open changes
  already modify it, and a third copy invites a merge that drops one.

## Decision

By: person (orchestrator, standing permission item 12)
Date: 2026-11-20
Rationale: Contained Lagrange behaviour change. A park on a red base or a broken slot is not the stream's own and must not trip its breaker; cause `base` keeps it apart from `host`. Downstream edits applied: spec, contract, tasks 1.1, design D4.
