# SCR-001: `coding-loop/FR-127` lands a lane with its own recipe, not the runner's

Status: accepted

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-127`
Iterations affected: 0 (raised while specifying `give-each-loop-role-a-versioned-skill`)
Cost to date on this criterion: $0.00

## Current text

> It SHALL merge a hand-back that passes into the
> local base, SHALL send one that fails back to the same lane with the
> findings, and SHALL never push.

and, in the requirement's first sentence:

> When no `lagrange-loop` MCP server is connected, the skill SHALL direct
> the orchestrator to run each approved, startable change in its own lane

## Why the loop cannot satisfy it

The owner decided on 2026-11-05 that the local loop works exactly like
the remote one, and that lane mode is an emulation of the runner that
must leave the same records, so that switching to the runner changes
nothing a reviewer reads (`run-the-loop-the-same-on-every-host`,
`give-each-loop-role-a-versioned-skill`). Read as written, FR-127 lets a
lane land as a plain merge: no archive commit made as the runner makes
it (`coding-loop/FR-020`), no verdict on the landed tree in the one
verdict record (`coding-loop/FR-032`), no review note
(`coding-loop/FR-043`). A base built in lane mode and one built by the
runner would differ in exactly the records a person reviews.

The first sentence also keeps lane mode for approved changes whenever
no MCP server is connected, even on a host where the loop's package
loads and could run the change itself. That is a second code path for
the same work on the same host.

## Fault layer

Spec

FR-127 predates the parity decision; it states what lane mode checks,
not which records it leaves.

## Proposed replacement

> When no `lagrange-loop` MCP server is connected and
> `Mix.Tasks.Lagrange.Loop` does not load in the product, the skill
> SHALL direct the orchestrator to run each approved, startable change
> in its own lane
>
> ...
>
> It SHALL land a hand-back that passes as `coding-loop/FR-145` says,
> writing the archive commit, the merge commit, the verdict record entry
> and the review note the runner writes, SHALL send one that fails back
> to the same lane with the findings, and SHALL never push.

S2's THEN becomes: "the base holds the lane's commits under one merge
commit whose tree holds the change archived, the verdict record holds
that tree, and no push ran".

## Behavior change?

**YES**

A lane-mode landing gains an archive commit, a verdict record entry and
a review note, and a host where the loop loads runs approved changes
through the loop instead of lanes. The owner decides; the orchestrator
skill keeps its current lane playbook until then.

## Blast radius

coupled
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/coding-loop/spec.md (FR-127's two sentences and S2's THEN)
- [ ] tasks.md (regenerate, do not hand-patch)
- [x] tests for `coding-loop/FR-127/S2`

## Alternatives considered

- Keep FR-127 and require parity only in the new change. Rejected: two
  approved texts would then disagree on how a lane lands.
- Drop lane mode now. Rejected: the runner has not shipped, and lanes
  are how approved changes move until it does.

## Decision

By: owner
Date: 2026-11-05
Rationale: Decided 2026-11-05: accepted as proposed. Authority: "Local loop must
work the same as the remote one" (owner, 2026-11-05, in chat). Applied
to `specs/coding-loop/spec.md`: FR-127's first sentence, its landing
sentence, and S2's THEN. The test for `coding-loop/FR-127/S2` is task
3.6, still deferred; it asserts the new THEN when written.
