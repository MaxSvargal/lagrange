# SCR-001: gates/FR-013 leans on a periodic Molecule run that will not be built

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

Recommended: accept; run `mix gatehouse.openspec.approve block-the-next-landing-on-a-red-full-run --reapprove --commit`, which moves `proposed/contract.yaml` over `contract.yaml`.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `gates/FR-013`
Iterations affected: 0 (found in the backlog review of 2026-11-10)
Cost to date on this criterion: $0.00

## Current text

> The full suite of `gates/FR-010` SHALL include every Molecule file that
> `gates/FR-005` runs. [...] For a head the full suite has a result for,
> the cadence of `gates/FR-005` (the tenth head, the day, and the 48-hour
> warning) and its sentence that the run does not fail a push SHALL NOT
> apply; `gates/FR-005` SHALL still run for a head the full suite has no
> result for.

and scenario `gates/FR-013/S3`, "a covered head skips the old cadence".

## Why the loop cannot satisfy it

`gates/FR-005` belongs to `report-what-the-canary-and-molecule-keys-miss`,
which is withdrawn in the same review: the canary is a gate step in
`ops/lib/gates.ex` now, and two keyless runs of the same Molecule files
would be two owners of one backstop. With it gone, FR-013 names a set of
files and a cadence that nothing defines, and S3 grades a run that will
not exist.

## Fault layer

Spec

The requirement borrowed its file set and its fallback from a sibling
draft instead of stating them.

## Proposed replacement

> The full suite of `gates/FR-010` SHALL include every tagged Molecule file
> of every package whose tier declares `{:scenario, fallback}`
> (`testing/FR-1072`). A file whose current key holds a recorded pass and
> which fails in the full suite SHALL make the status `red`, SHALL be named
> with its key's inputs, and its pass SHALL be removed from the store, so
> the next gate runs the file. A Molecule file that fails with no recorded
> pass SHALL make the status `red` and be named as a failure. A `green`
> full suite SHALL be recorded as the evidence that the keyed passes of its
> head held.

`gates/FR-013/S3` is removed from the spec and from `proposed/contract.yaml`.
Task 4.1 grades S1, S2 and S4 and no longer waits for the canary change.
`depends_on` drops `report-what-the-canary-and-molecule-keys-miss`. The
proposal and design name this change as the one owner of the keyless run.

## Behavior change?

**NO**

The file set is the one `gates/FR-005` named, written out. A contradicted
pass is red, removed from the store and named, as before. A head the full
suite did not cover was to fall back to a run that was never built; it is
reported after 24 hours by `gates/FR-011`, as the approved text already
says. Nothing a person sees today changes.

## Blast radius

contained
Capabilities affected: gates

## Downstream regeneration required

- [x] contract.yaml (`proposed/contract.yaml`, `gates/FR-013/S3` removed)
- [x] specs/gates/spec.md
- [x] tasks.md
- [ ] tests for `gates/FR-013/S1`, `S2` and `S4` (not written yet)

## Alternatives considered

- Keep `report-what-the-canary-and-molecule-keys-miss` for its fallback
  run: rejected, two keyless runs of one file set, one warn-only and one
  red, with a cadence rule to arbitrate between them.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; the reapproval 23c5445241 (2026-11-10) moved proposed/contract.yaml over contract.yaml, so gates/FR-013/S3 is gone and the spec delta and task 4.1 already carry the replacement text.
Superseded-by: commit 23c5445241 (Approve block-the-next-landing-on-a-red-full-run)
