# SCR-004: every hand-off trigger replaces the operator's only window with a new session

Status: accepted

Recommended: turn the three hand-off triggers off by default, hand off only at a trigger the operator turned on or when the operator asks, and otherwise keep the session through a compaction, resuming from the brief.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-198`, `coding-loop/FR-199`
Iterations affected: 0 (found while drafting `plan-each-orchestrator-window-and-review-it`)
Cost to date on this criterion: $0.00

## Current text

> `mix lagrange.loop handoff --check` and the MCP tool SHALL answer `due: compaction` when the session reports a compaction and `loop: [orchestrator: [handoff: [on_compaction:]]]` is true, `due: context` when the reported context size is at least `context_tokens:`, `due: landings` when the loop's events show at least `landings:` landings since the time the session reports as its start, and `due: none` otherwise, each with its figures, a `nil` setting turning its trigger off.

(`coding-loop/FR-198`; `design.md` D8 gives the starting values `on_compaction: true`, `context_tokens: 250000`, `landings: 5`, and SCR-001 adds that `context_tokens` is set below the client's compaction size and that the orchestrator never compacts.)

> that at `due:` from `handoff --check`, or on the hook's instruction, it runs `handoff`; and that it then hands off, in the desktop app by the session hand-off tool with the resume prompt, and elsewhere by ending its turn with the `resume:` line as the last line, never with a question.

(`coding-loop/FR-199`.)

## Why the loop cannot satisfy it

The owner decided on 2026-11-23, in the orchestrator chat:

> Our loops already are a Ralph loop, and the orchestrator is the operator's only window; it is compacted very rarely and that is acceptable. What matters is kept in the artifacts and the memory of the loops and of the orchestrator anyway.

and, asked whether to close a window in place and hand off only on the operator's request with the triggers off by default: "Yes". (Translated from Russian.)

With the starting values, the session hands off after 5 landings or at 250000 tokens, and in the desktop app each hand-off opens a new session: the operator's window moves every few hours. SCR-001 made it stricter: the orchestrator must hand off before any compaction. Both follow `FR-198` and `FR-199` as written, so the operator's decision cannot hold without a change to the text.

## Fault layer

Spec. The code does what `FR-198` and `FR-199` say.

## Proposed replacement

`coding-loop/FR-198`, the first sentence:

> `mix lagrange.loop handoff --check` and the MCP tool SHALL answer `due: compaction` when the session reports a compaction and `loop: [orchestrator: [handoff: [on_compaction:]]]` is true, `due: context` when the reported context size is at least `context_tokens:`, `due: landings` when the loop's events show at least `landings:` landings since the time the session reports as its start, and `due: none` otherwise, each with its figures, a `nil` setting turning its trigger off. Each trigger SHALL be off unless the operator's settings turn it on: the defaults SHALL be `on_compaction: false`, `context_tokens: nil` and `landings: nil`.

scenario `S8`'s GIVEN, which relied on the default:

> - **GIVEN** the exported settings with `on_compaction: true` and the `SessionStart` input with source `compact` for a session that ran `brief --orchestrator`

and a new scenario:

> #### Scenario: the defaults raise no trigger {#coding-loop/FR-198/S10}
> - **GIVEN** the default `handoff:` settings and a session that reports a compaction, a context size of 300000 and six landings since its start
> - **WHEN** `handoff --check` runs and two tool calls finish in the session
> - **THEN** it answers `due: none`, and the hook adds no trigger

`coding-loop/FR-199`, the clause on hand-off:

> that at `due:` from `handoff --check`, or on the hook's instruction, or when the operator asks for a fresh session, it runs `handoff`; that it then hands off, in the desktop app by the session hand-off tool with the resume prompt, and elsewhere by ending its turn with the `resume:` line as the last line, never with a question; and that otherwise it keeps the session, a compaction included, and its first loop call after a compaction is `brief --orchestrator`.

## Behavior change?

**YES**

By default the orchestrator no longer hands off: it keeps the operator's one window through landings, a large context and a compaction. A hand-off happens at a trigger the operator turns on, or when the operator asks.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/coding-loop/spec.md (the `FR-198` first sentence, `S8`'s GIVEN and new `S10`, the `FR-199` hand-off clause)
- [x] tasks.md (task 8.1)
- [ ] tests for `coding-loop/FR-198/S8`, `S10`, `coding-loop/FR-199/S1`

## Alternatives considered

Keep the hand-off and close the orchestrator's window just before it (`plan-each-orchestrator-window-and-review-it`, design Open Question 1, option b). Rejected by the owner: the operator would still change windows at every trigger.

Delete the hand-off. Rejected: a harness that cannot compact, or an operator who wants a fresh session, still needs it, and the triggers cost nothing while off.

## Decision

By: person
Date: 2026-11-23
Rationale: the owner answered "Yes" in the orchestrator chat to option (a) of `plan-each-orchestrator-window-and-review-it` design Open Question 1: one window that may compact, hand-off only on the operator's request or a trigger they turn on, triggers off by default. Supersedes SCR-001's replacement text.
Applied: 2026-11-23, the replacement text to `coding-loop/FR-198` (first sentence, `S8`'s GIVEN, new `S10`) and `coding-loop/FR-199` in this change's `specs/coding-loop/spec.md`, and task 8.1 in `tasks.md`.
