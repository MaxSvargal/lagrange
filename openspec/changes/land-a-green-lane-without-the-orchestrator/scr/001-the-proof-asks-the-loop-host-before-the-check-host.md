# SCR-001: `coding-loop/FR-682` takes the seats in `Remote.seats/1` order, which puts the loop host before the check host

Status: accepted

Recommended: the remote proof asks the seats the host seats file names first (`testing/FR-1437`, the fleet's check hosts), then the other seats of `Remote.seats/1`, each group in its order; add scenario S5.

## Trigger

Signature: spec-gap
Criterion: coding-loop/FR-682
Iterations affected: 0
Cost to date on this criterion: one review of the order on the loop host

## Current text

> the lander's `prepush` step of `coding-loop/FR-155` SHALL send the lane's clean head to
> the repository's remote seats (`Gatehouse.HeavyRun.Remote.seats/1`), in
> their order, as a `prepush` run of `lagrange-lane-gate` (`deployment/FR-422`),

## Why the loop cannot satisfy it

The change exists to prove a lane off the loaded loop host. On the loop host
130.17.17.61 `Remote.seats/1` gives the `.gatehouse.exs` seats first, which
for Lagrange is the hand-back seat `dev1@130.17.17.61` (`.gatehouse.exs`
`handback:`), and then the host seats file's seats, the fleet's check host
`gate@178.172.172.255` (`testing/FR-1437/S1` fixes that order: "they are
`dev1` and `check`"). Taken in that order, every proof with a free seat on
130 runs on 130 itself, and the check host is asked only when 130 is busy.
`Remote.seats/1` cannot change its order without breaking `testing/FR-1437/S1`
and the heavy route's tie order (`testing/FR-1445`).

## Fault layer

Spec

## Proposed replacement

> the lander's `prepush` step of `coding-loop/FR-155` SHALL send the lane's clean head to
> the repository's remote seats (`Gatehouse.HeavyRun.Remote.seats/1`), the
> seats the host seats file names (`testing/FR-1437`) first and the others
> after them, each in their order, as a `prepush` run of `lagrange-lane-gate`
> (`deployment/FR-422`),

New scenario:

> #### Scenario: the host file's seats are asked first {#coding-loop/FR-682/S5}
> - **GIVEN** `land: [proof: :remote]`, a checkout with the hand-back seat `dev1`, a host seats file naming `check` for it, both seats green, and a queued lane `x`
> - **WHEN** the lander runs
> - **THEN** `check` ran `prepush` on `x`'s head, `x` is landed, and `dev1` ran nothing

## Behavior change?

**YES**

Only the order the remote proof asks its seats in. `Remote.seats/1`, the
heavy route and `land: [proof: :local]` are unchanged.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] specs/landing/spec.md (the sentence above and scenario S5)
- [x] contract.yaml (`coding-loop/FR-682/S5`, `test/gatehouse/open_spec/land_remote_proof_test.exs`, app `gatehouse_openspec`)
- [x] tasks.md (task 1.2: S5 first, then `Remote.seats/2` with `host_first: true` and its use in `Land.Steps`)

## Alternatives considered

- Name the check host in Lagrange's `.gatehouse.exs` `heavy: [seats:]`.
  Rejected: a host address in the product's file, and every workstation
  and host would take it, not only the hosts whose fleet names it.
- Reorder `Remote.seats/1` for everyone. Rejected: breaks
  `testing/FR-1437/S1` and moves the heavy route's ties.
- Skip a seat whose host is this machine. Rejected: the workstation lands
  too and would still ask 130 first.

## Decision

By: person (owner, standing permissions 12 and 13)
Date: 2026-11-21
Rationale: accepted as recommended; the proof exists to run off the loaded loop host, and the host seats file is where the fleet names the check hosts. Contained: only the order the remote proof asks its seats in changes.
