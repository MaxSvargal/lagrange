# SCR-002: deployment/FR-443 holds main whenever it differs from green, and deployment/FR-303/S2 forwards main from a mirror with no green

Status: accepted

Recommended: accept; FR-443 holds `main` only when the mirror has a `green` that names another commit, so a mirror without `green` forwards `main` as `deployment/FR-303` says.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `deployment/FR-443` and `deployment/FR-303/S2`
Iterations affected: 0 (found while implementing task 3.2)
Cost to date on this criterion: $0.00

## Current text

> For a repository row with `forward:`, the mirror's forward of
> `deployment/FR-303` SHALL push `refs/heads/main` to the forward URL only
> when the mirror's `main` and `green` name the same commit after the push;

`deployment/FR-303/S2` and the forward-key test of `deployment/FR-303/S1`
push `main` alone to a mirror that has no `green`, and require the forward
target to receive `main`.

## Why the loop cannot satisfy it

Read strictly, a mirror with no `green` ref never has `main` and `green`
naming the same commit, so FR-443 holds its `main` forever, while
FR-303/S2 requires that `main` to reach the target. A mirror with no
`green` has no proof that could ever release a held `main`: no
`lagrange-green` runs for it.

## Fault layer

Spec

FR-443 was written for the mirrors that carry `green`; it does not say what
a mirror without one does.

## Proposed replacement

> For a repository row with `forward:`, the mirror's forward of
> `deployment/FR-303` SHALL push `refs/heads/main` to the forward URL only
> when the mirror has no `green`, or its `main` and `green` name the same
> commit after the push;

## Behavior change?

**NO**

A mirror without `green` forwards as it does today; every mirror with
`green` is held as FR-443 says. The implementation of task 3.2 follows the
proposed text.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml (none)
- [ ] specs/loop-host/spec.md (the first sentence of `deployment/FR-443`)
- [ ] tasks.md (none)
- [ ] tests (none; FR-303/S2 and FR-443/S1 already hold under the proposed text)

## Alternatives considered

- Hold `main` on a mirror with no `green`: rejected, it breaks
  `deployment/FR-303/S2` and holds `main` with nothing to release it.
- Change FR-303/S2 to push `green` too: rejected, it rewrites an approved
  scenario of another change to fit a narrower one.

## Decision

By: person (running ~/orch/landfix-work/accept.sh of lane landfix-1125)
Date: 2026-11-25
Rationale: as recommended; the requirement text now matches the behaviour carried from land/train-1121L-1122 and its tests; contained. Replacement text applied to the change spec.
