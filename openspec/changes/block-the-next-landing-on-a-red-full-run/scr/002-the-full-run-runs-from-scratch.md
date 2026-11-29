# SCR-002: testing/FR-1131 widens a run that no longer exists

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

Recommended: accept; run `mix gatehouse.openspec.approve block-the-next-landing-on-a-red-full-run --reapprove --commit`, which moves `proposed/contract.yaml` over `contract.yaml`.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `testing/FR-1131`
Iterations affected: 0 (found in the backlog review of 2026-11-10)
Cost to date on this criterion: $0.00

## Current text

In the withdrawn `cut-the-prepush-wall-time` (approved 2026-11-09):

> The periodic full run (`gates/FR-005`) SHALL run every
> `integration_docker` file of every gate lane, not only the Molecule
> files, and SHALL run them from scratch [...] A file that passes in a
> gate run and fails in the full run SHALL be reported as a contradicted
> pass as `gates/FR-005` says, naming which of these settings the full run
> used.

## Why the loop cannot satisfy it

`gates/FR-005` was withdrawn with
`report-what-the-canary-and-molecule-keys-miss` (this change's SCR-001):
the keyless full run of `gates/FR-010` is the one backstop, and
`gates/FR-013` its contradicted-pass rule. The requirement names a run and
a rule nothing defines, and its owner was folded into
`slim-the-docker-tier`.

## Fault layer

Spec

The requirement was written against a draft that was later folded into
this change.

## Proposed replacement

`testing/FR-1131` moves into this change's delta (`specs/testing/spec.md`):

> `testing/FR-1131` - the keyless full run runs the heavy tier from
> scratch. The keyless full run of `gates/FR-010` SHALL run every
> `integration_docker` file of every gate lane, not only the Molecule
> files, and SHALL run them from scratch [same list of settings]. A file
> that passes in a gate run and fails in the full run SHALL be a
> contradicted pass as `gates/FR-013` says, and its report SHALL name
> which of these settings the full run used.

Scenarios S1 and S2 keep their text except "a full run that is due",
which reads "a head with no full-run note". They are graded in
`ops/test/full_run_molecule_test.exs` beside `gates/FR-013`. Task 4.4,
design Decision 7 and the proposal carry it.

## Behavior change?

**YES**

The rule itself was approved in `cut-the-prepush-wall-time`, but it now
runs at the full run's cadence (each new head of `main` with no note)
instead of the withdrawn daily cadence of `gates/FR-005`. Each full run
gains one serial from-scratch Docker pass (about 2230 s, MEASURED
2026-11-09), on the loop host and off the push path.

## Blast radius

coupled
Capabilities affected: testing, gates

## Downstream regeneration required

- [x] contract.yaml (`proposed/contract.yaml`, `testing/FR-1131/S1` and `S2` added)
- [x] specs/testing/spec.md (new)
- [x] tasks.md (4.4), design.md (Decision 7), proposal.md
- [ ] tests for `testing/FR-1131/S1` and `S2` (not written yet)

## Alternatives considered

- Run the from-scratch form on every Nth full run only: rejected for now,
  a fault a shortcut hides would then stay green for N heads; revisit if
  the loop host's full run outgrows the gap between pushes of `main`.
- Drop `testing/FR-1131`: rejected, the cuts of `slim-the-docker-tier`
  would then have no check against the real thing.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; the reapproval 23c5445241 (2026-11-10) added testing/FR-1131/S1 and S2 to contract.yaml, and specs/testing/spec.md, task 4.4 and design Decision 7 already carry FR-1131 against the keyless full run.
Superseded-by: commit 23c5445241 (Approve block-the-next-landing-on-a-red-full-run)
