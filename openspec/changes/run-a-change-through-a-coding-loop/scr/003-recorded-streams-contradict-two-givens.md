# SCR-003: the real agent CLI's recordings contradict the GIVENs of FR-052/S4 and FR-053/S7

Status: accepted
Decision: owner, 2026-11-06: accepted as proposed; see `## Decision`.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-052/S4`, `coding-loop/FR-053/S7`
Iterations affected: 0 (raised by task 2.7's recordings of 2026-11-06)
Cost to date on this criterion: $1.20 (three recordings of three sessions)

## Current text

> **GIVEN** a `stream-json` transcript recorded from the agent CLI over
> one session of three model calls, whose per-call input, cache-creation
> and cache-read tokens peak at the second call, and whose `result` event
> carries usage summed over the session

> **GIVEN** two `stream-json` transcripts recorded from the agent CLI
> with the loop's hook installed, one per channel, each naming its CLI
> version, where the hook's output carries a marker token and the
> model's text before the turn ends names that token in exactly one of
> them

## Why the loop cannot satisfy it

Task 2.7 recorded the sessions with `record.sh` on Claude Code 2.1.280
and `claude-opus-5-5`, three times on 2026-11-06.

- Every model call of a session carries the whole session so far, so
  the per-call context grows with each call: 27670, 54515 and 54712
  tokens in the kept recording, and the same shape in the two others
  (four calls once, when the model read the long file twice). No
  session without a compaction peaks before its last call, and a
  compaction is what FR-053 keeps out of a normal task. The `result`
  event sums 136897, so the property S4 guards (the peak is one call's
  context, not the session's sum) holds and is tested; only the
  GIVEN's "at the second call" cannot be recorded.
- The model named the marker in both channel recordings, in all three
  runs: the hook's `additionalContext` and its `decision: "block"` with
  `reason` both reach a running `claude -p` turn. "Exactly one" cannot
  be recorded. FR-053's requirement already decides this case: it uses
  `additionalContext` unless the recording shows it does not reach the
  model.

## Fault layer

Spec

The GIVENs fix the outcome of a recording before it was made; the
design's task 2.7 exists because neither fact was known.

## Proposed replacement

> **GIVEN** a `stream-json` transcript recorded from the agent CLI over
> one session of at least three model calls, whose largest per-call
> input, cache-creation and cache-read tokens are below the usage the
> `result` event sums over the session

S4's THEN becomes: "the session's peak equals the largest call's sum of
input, cache-creation and cache-read tokens, not the `result` event's
total, and the run event records that figure".

> **GIVEN** two `stream-json` transcripts recorded from the agent CLI
> with the loop's hook installed, one per channel, each naming its CLI
> version, where the hook's output carries a marker token and the
> model's text before the turn ends names that token in one or both of
> them

S7's THEN becomes: "it uses `additionalContext` when that transcript's
model text names the token, else the `block_reason` channel, and the
test fails when the hook's channel differs".

## Behavior change?

**NO**

The runner already keeps the largest call's context as the peak, and
the hook already answers through `additionalContext`. Under the
current and the proposed text the same code passes and the same
injections fail: reading the peak from the `result` event's usage, and
answering through `block` while `additionalContext` reaches the model.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/coding-loop/spec.md (the GIVENs and THENs of S4 and S7, applied)
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `coding-loop/FR-052/S4`, `coding-loop/FR-053/S7`
  (`recorded_stream_test.exs` already asserts the proposed text)

## Alternatives considered

- Hand-edit a recording so its peak falls on the second call. Rejected:
  a fixture that the CLI never produced repeats the assumption task 2.7
  was written to check.
- Record a session that compacts so its context drops. Rejected: the
  loop never asks for a compaction, and a short fixture cannot reach
  the window that triggers one.
- Keep "exactly one" and drop the `block` recording. Rejected: the
  `block` recording is the evidence the fallback channel works, which
  the design's fallback rests on.

## Decision

Decided 2026-11-06: accepted as proposed (owner, 2026-11-06): the
recorded wording replaces the GIVENs and THENs of
`coding-loop/FR-052/S4` and `coding-loop/FR-053/S7`. Applied to
`specs/coding-loop/spec.md`, where both requirements are added by this
change, so the archive carries the text into `openspec/specs/`.
`contract.yaml` and the tests do not change: `recorded_stream_test.exs`
already asserts the accepted text.
