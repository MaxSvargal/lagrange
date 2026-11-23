# SCR-001: the early-stop rule for loop sessions also makes the orchestrator leave the operator's only window

Status: accepted

Recommended: keep `coding-loop/FR-226` for loop sessions, drop its sentence that moves the orchestrator's `due: context` below the compaction size and tells it to hand off before compacting, and keep only the subagent and clearing rules for the orchestrator.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-226`, scenario `coding-loop/FR-226/S8`
Iterations affected: 0 (found while drafting `plan-each-orchestrator-window-and-review-it`)
Cost to date on this criterion: $0.00

## Current text

> `mix lagrange.loop handoff --check` (`coding-loop/FR-198`) SHALL answer `due: context` at a size lower than the one at which the client compacts, and the orchestrator skill SHALL say to hand off at the next batch boundary from its handoff file, never to compact and then reset, to send a bulky read to a subagent, and to clear a stale tool result in place of summarising it.

## Why the loop cannot satisfy it

The owner decided on 2026-11-23 that the orchestrator is the operator's only window, that it may compact, and that the hand-off triggers are off by default and a hand-off happens only on the operator's request (`hand-the-orchestrator-to-a-fresh-session`, SCR-004, quoting the owner). This sentence requires `due: context` to be set and to fire before any compaction, and the skill to hand off then. Both cannot hold.

The sentence is the only part of `FR-226` about the orchestrator; the rest binds loop sessions, which this SCR leaves as they are.

## Fault layer

Spec. Task 7.5 is not started, so no code follows the sentence yet.

## Proposed replacement

> The orchestrator's own session keeps the triggers of `coding-loop/FR-198` as its operator sets them, and SHALL NOT be bound by this requirement's stop: the orchestrator skill SHALL say to send a bulky read to a subagent and to clear a stale tool result in place of summarising it.

and `S8`:

> #### Scenario: the orchestrator keeps its context lean {#coding-loop/FR-226/S8}
> - **GIVEN** the orchestrator skill's files
> - **WHEN** the plugin text test reads them
> - **THEN** they say to send bulky reads to a subagent and to clear stale tool results, and no file says to hand off before a compaction

## Behavior change?

**YES**

The orchestrator is no longer told to hand off before a compaction, and `context_tokens` is no longer lowered for it. Loop sessions are unchanged.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/coding-loop/spec.md (the last sentence of `FR-226`, scenario `S8`)
- [x] tasks.md (task 7.5)
- [ ] tests for `coding-loop/FR-226/S8`

## Alternatives considered

Leave the sentence and let `context_tokens` default to `nil`. Rejected: the requirement would still order the skill to hand off before a compaction, against the owner's decision and `FR-199` as SCR-004 amends it.

## Decision

By: person
Date: 2026-11-23
Rationale: the owner answered "Yes" in the orchestrator chat to option (a) of `plan-each-orchestrator-window-and-review-it` design Open Question 1, which names this change: the orchestrator closes a window in place and hands off only on the operator's request.
Applied: 2026-11-23, the replacement text to `coding-loop/FR-226` and `S8` in this change's `specs/coding-loop/spec.md`, and task 7.5 in `tasks.md`.
