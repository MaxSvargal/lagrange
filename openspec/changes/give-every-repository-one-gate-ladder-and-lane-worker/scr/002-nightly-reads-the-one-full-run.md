# SCR-002: gates/FR-007 cites two requirements that will not exist

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

Recommended: accept; run `mix gatehouse.openspec.approve give-every-repository-one-gate-ladder-and-lane-worker --reapprove --commit`, which moves `proposed/contract.yaml` over `contract.yaml`.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `gates/FR-007`
Iterations affected: 0 (found in the backlog review of 2026-11-10)
Cost to date on this criterion: $0.00

## Current text

> `prepush` SHALL run on the affected projects and SHALL pass without
> running a test when the tree's verdict is recorded (`gates/FR-003`).
> [...] `nightly` SHALL run every `land` step plus the canary over the
> products, the mutation step and the periodic backstop of
> `gates/FR-005`, and SHALL write its rows to the catch ledger under the
> gate name `nightly`.

## Why the loop cannot satisfy it

`gates/FR-003` was cut from `land-every-lane-through-one-queue`: the
pre-push hook already runs only fast checks, and the verdict keyed by
tree hash is `testing/FR-1033`'s record. `gates/FR-005` was withdrawn with
`report-what-the-canary-and-molecule-keys-miss`: the keyless full run of
`gates/FR-010` (`block-the-next-landing-on-a-red-full-run`) is the one
backstop. FR-007 would point at two ids nothing defines.

## Fault layer

Spec

The requirement cited drafts that were later folded into other owners.

## Proposed replacement

> `prepush` SHALL run on the affected projects and SHALL pass without
> running a test when the tree's verdict is recorded in the record of
> `testing/FR-1033`. [...] `nightly` SHALL run every `land` step plus the
> canary over the products and the mutation step, SHALL take the keyless
> full run of `gates/FR-010` as its keyless suite and not run one of its
> own, and SHALL write its rows to the catch ledger under the gate name
> `nightly`.

Task 2.1, the design and the proposal name the same two owners.
`depends_on` gains `block-the-next-landing-on-a-red-full-run`.

## Behavior change?

**NO**

The fast path and the backstop do the same thing for a person; only the
requirement that provides each changes. Scenarios `gates/FR-007/S1` to
`S3` keep their text, and the proposed contract equals the approved one.

## Blast radius

contained
Capabilities affected: gates

## Downstream regeneration required

- [x] contract.yaml (`proposed/contract.yaml`, ids unchanged)
- [x] specs/gates/spec.md
- [x] tasks.md
- [ ] tests for `gates/FR-007/S1` to `S3` (not written yet)

## Alternatives considered

- Keep a periodic backstop inside `nightly`: rejected, a second keyless
  run beside `gates/FR-010`.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; commit 74c5fd71bc (2026-11-10) already wrote the replacement into gates/FR-007 (the testing/FR-1033 record and the keyless full run of gates/FR-010), and depends_on holds block-the-next-landing-on-a-red-full-run; the contract ids did not change, so no reapproval is due.
Superseded-by: commit 74c5fd71bc (Propose SCR-002: the nightly rung reads the one full run)
