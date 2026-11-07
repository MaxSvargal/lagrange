# SCR-001: the orchestrator's hand-off fires after its session compacted, when the summary has already replaced the work

Status: proposed

Recommended: keep the three triggers, make `due: context` the first-line trigger at a size below the client's compaction size, and keep `due: compaction` only as the late fallback that reports a compaction that already happened.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-198`
Iterations affected: 0 (found while drafting `keep-loop-agents-silent-until-the-handoff`, `coding-loop/FR-226`)
Cost to date on this criterion: $0.00

## Current text

> `mix lagrange.loop handoff --check` and the MCP tool SHALL answer `due: compaction` when the session reports a compaction and `loop: [orchestrator: [handoff: [on_compaction:]]]` is true, `due: context` when the reported context size is at least `context_tokens:`, `due: landings` when the loop's events show at least `landings:` landings since the time the session reports as its start, and `due: none` otherwise

`design.md` D8 of this change gives the starting values `on_compaction: true`, `context_tokens: 250000` and `landings: 5`.

## Why the loop cannot satisfy it

`coding-loop/FR-033` and `coding-loop/FR-053` say that the loop never summarises a session and never sends a compaction, and that a compaction is a last fallback counted as a failure of the stop. `coding-loop/FR-198` makes the compaction itself the first trigger of the orchestrator's hand-off: the hand-off runs after the client has replaced the session's history by a summary of unknown quality, and then resets it. Both steps are paid for (the summary is generated, then the fresh session re-reads the brief), and the brief written after the compaction is built by a session that has already lost its tool results.

The two texts do not contradict each other as written, because `FR-033` binds the coder sessions and `FR-198` the orchestrator. They contradict in intent, which `coding-loop/FR-226` makes explicit: no loop session compacts, and an orchestrator hands off at a batch boundary before the client compacts. With `context_tokens: 250000` as a starting value, whether `due: context` fires before a client that compacts at a smaller size is left to chance.

## Fault layer

Spec. The behavior is what `FR-198` says; the code and tasks of this change follow it as written. Implementing it faithfully gives the late hand-off.

## Proposed replacement

> `mix lagrange.loop handoff --check` and the MCP tool SHALL answer `due: context` when the reported context size is at least `context_tokens:`, which SHALL be set below the size at which the client compacts, `due: landings` when the loop's events show at least `landings:` landings since the time the session reports as its start, `due: compaction` when the session reports a compaction that has already happened and `loop: [orchestrator: [handoff: [on_compaction:]]]` is true, and `due: none` otherwise, each with its figures, a `nil` setting turning its trigger off. A hand-off SHALL be made at the next batch boundary from the handoff file, and the orchestrator SHALL NOT compact and then reset.

`design.md` D8 starting values: `context_tokens` lowered to a size below the client's compaction size (the figure is a guess until measured, as the other starting values are), `on_compaction` and `landings` unchanged.

## Behavior change?

**YES**

The order and the meaning of the triggers change: `due: context` is the expected first trigger and `due: compaction` reports a compaction that should not have happened. A hand-off that used to follow a compaction now precedes it. A person decides because the orchestrator's session lengths and the hand-off cadence change.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/coding-loop/spec.md (the `FR-198` text and its scenario `S1`)
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `coding-loop/FR-198/S1`, `S2`

## Alternatives considered

Leave `FR-198` as it is and let `coding-loop/FR-226` state that `context_tokens` is set below the compaction size. Rejected: `FR-198` would still name the compaction as the first trigger, and two requirements would then say different things about the same command.

Delete `due: compaction`. Rejected: a client can compact without being asked, and the fallback tells the orchestrator that the hand-off came late, which the loop counts.

## Decision

<!-- Left empty until the person decides. `mix gatehouse.needs_person
     --accept <this file>` sets `Status: accepted` and fills the lines;
     otherwise set `Status:` to accepted, rejected or superseded and fill
     them, with `Superseded-by: <SCR path or change>` for superseded. -->

By:
Date:
Rationale:
