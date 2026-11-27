# SCR-001: one change owns the cost of the Docker and Molecule tier

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

Recommended: accept; run `mix gatehouse.openspec.approve slim-the-docker-tier --reapprove --commit`, which moves `proposed/contract.yaml` over `contract.yaml`.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: duplicate ownership
Criterion: `testing/FR-1120` to `testing/FR-1131`
Iterations affected: 0 (found in the backlog review of 2026-11-10)
Cost to date on this criterion: $0.00

## Current text

`cut-the-prepush-wall-time` (approved 2026-11-09, depends only on this
change) held `testing/FR-1120` to `FR-1131`: per-test and container-mount
keys, one replay per play, the cross-step fail-fast, per-package suite
edges, the static step skip, readiness waits, stage times, the retry
classification, Ansible connection settings and non-durable scratch
clusters, plus `testing/FR-1131`, which widened the periodic full run of
`gates/FR-005` to run the Docker tier from scratch.

## Why the loop cannot satisfy it

Two approved changes cut the same tier's wall time and read each other's
machinery (`LagrangeHost.MovedChecks`, the waited time of
`testing/FR-1093`, the baked image of `testing/FR-1090`). Their tasks
interleave across the two branches, and their "measure, then land" steps
each measured half a change. `gates/FR-005` was withdrawn with
`report-what-the-canary-and-molecule-keys-miss`, so `testing/FR-1131`
widened a run that no longer exists.

## Fault layer

Spec

Two changes written two days apart split one cost reduction.

## Proposed replacement

- `testing/FR-1120` to `FR-1130` move into this change's delta with
  their text and scenario ids unchanged, and their scenarios into
  `proposed/contract.yaml`.
- `testing/FR-1131` moves to `block-the-next-landing-on-a-red-full-run`
  (its SCR-002), which owns the keyless full run of `gates/FR-010` that
  replaced `gates/FR-005`.
- Tasks: the withdrawn change's baseline is task 1.2, its groups 2 to 11
  are groups 7 to 16, its measure and docs tasks join group 17 (17.2,
  17.3), and the gates task is 18.1. Its from-scratch task moves to block.
- Design: its context, decisions D1 to D11 (now Decisions 8 to 18),
  reuse rows, risks, enforcement and migration plan join this design;
  each `gates/FR-005` reference reads `gates/FR-010` or `gates/FR-013`.
- `depends_on` gains `block-the-next-landing-on-a-red-full-run`.
- `cut-the-prepush-wall-time` is withdrawn.

## Behavior change?

**NO**

Every requirement and scenario was approved in one of the two changes, and
none of their text changes. The only move is the from-scratch run, which
keeps its rule under the owner of the one keyless run.

## Blast radius

coupled
Capabilities affected: testing

## Downstream regeneration required

- [x] contract.yaml (`proposed/contract.yaml`, `testing/FR-1120/S1` to `FR-1130/S3` added)
- [x] specs/testing/spec.md
- [x] tasks.md, design.md, proposal.md
- [ ] tests for `testing/FR-1120` to `FR-1130` (not written yet)

## Alternatives considered

- Keep both changes and only repoint `testing/FR-1131`: rejected, two
  approved changes would still split one tier's cost and its measurement.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; the reapproval 2f3c998fe6 (2026-11-10) put testing/FR-1120 to FR-1130 into this change's delta and contract.yaml, depends_on holds block-the-next-landing-on-a-red-full-run, FR-1131 lives there, and cut-the-prepush-wall-time is gone from the tree.
Superseded-by: commit 2f3c998fe6 (Approve slim-the-docker-tier)
