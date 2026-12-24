# SCR-002: A test's fixture project has no bump to take

Status: accepted

Recommended: a) ask `mix hex.outdated` in each audited project but a test's fixture.

## Trigger

Signature: contradiction
Criterion: `testing/FR-1385`
Iterations affected: the proof of c4d3cbe0, ended at "mix hex.outdated could not run" in `packages/lagrange_hosting/test/fixtures/fresh_host_prewarm` and `packages/visitor_sign_in`
Cost to date on this criterion: one nightly proof

## Current text

> one candidate for each direct dependency of each audited project whose latest
> release lies outside its requirement

## Why the loop cannot satisfy it

A fixture pins its dependencies to make its test's case; raising them proves
nothing for a product. Its dependencies are never fetched, so `mix hex.outdated`
cannot run there and the whole report fails. A package whose dependencies were
never fetched fails the same way; that part is a defect, and the task now runs
`mix deps.get --check-locked` first.

## Fault layer

Spec

## Proposed replacement

a) "... of each audited project outside `test/fixtures/` whose latest release ...".
   The advisories of a fixture's lock stay audited
   (`test/gatehouse/deps_drift_test.exs`).
b) Leave the text; the task fetches and asks fixtures too.

## Behavior change?

**YES**

A breaking release in a fixture is no candidate. Already in lane lgturns-1224 by the
owner's order of 2026-12-24.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] specs/testing/spec.md

## Alternatives considered

None.

## Decision

By: orchestrator, under grant 13 of 2026-11-14
Date: 2026-12-24
Rationale: Option a). A fixture is raised for no product; its advisories stay audited.
