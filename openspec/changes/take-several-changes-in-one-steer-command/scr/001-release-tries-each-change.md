# SCR-001: `release` of several changes is all or nothing here and per target in a later change

Status: accepted

Recommended: accept; `release` drops each claim it may and names the others, `claim` stays all or nothing.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-2255/S2`
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> A `release` of several changes without `--force` SHALL drop no claim when any of them is held by another, exit 1 naming each and saying that nothing was dropped.

## Why the loop cannot satisfy it

`coding-loop/FR-12411` of `batch-the-loops-verbs-and-its-tick`, approved later, names `release` among the
verbs that act on every target, print one line for each and exit non-zero when any was refused. For
`release A B` with B held by another, the first text keeps A's claim and the second drops it.

## Fault layer

Spec

## Proposed replacement

> A `release` of several changes without `--force` SHALL drop each claim this branch holds, keep each one held by another, exit 1 naming every kept one with its holder.

In `coding-loop/FR-2255/S2` the plain release exits 1 naming B's holder, drops A's claim and keeps B's; the
forced release then drops B's.

## Behavior change?

**YES**

A partly refused `release` drops the claims it may, where it dropped none.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `coding-loop/FR-2255/S2` (`batch_steer_test.exs` holds the new release half)

## Alternatives considered

- Leave `release` all or nothing and take it out of `coding-loop/FR-12411`: rejected, an orchestrator would
  again release one by one after a refusal, and a release of one's own claim harms no other.
- Make `claim` per target too: rejected, a lane that takes half of its changes works on a set nobody planned.

## Decision

By: orchestrator (standing permission 12, contained)
Date: 2026-12-29
Rationale: The later approved `coding-loop/FR-12411` already names `release` among the verbs that act per target, and
dropping one's own claim harms no other holder. The contract row and the delta text are a person's step.
