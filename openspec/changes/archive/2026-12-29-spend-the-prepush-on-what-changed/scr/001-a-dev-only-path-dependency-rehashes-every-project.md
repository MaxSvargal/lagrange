# SCR-001: a change to a dev and test path dependency rehashes every project

Status: accepted

Recommended: accept; port SCR-002 of `slim-the-docker-tier`, which the owner accepted on 2026-11-16, to `testing/FR-1125`, which moved into this change the same day.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: repeat-gap
Criterion: `testing/FR-1125`
Iterations affected: 0 (the accepted text landed in `slim-the-docker-tier`, which no longer holds the requirement)
Cost to date on this criterion: $0.00

## Current text

> `boundary.packages` and `sobelow` SHALL record a project as passed in
> the pass store under a hash of the project's files outside `test/`,
> `deps/` and `_build/`, the lock, the files of the path dependencies the
> project compiles against, the step's configuration and the tool's
> version, and SHALL skip, printing it as passed on that hash, a project
> whose hash has a recorded pass. A project with an input that cannot be
> hashed SHALL be run.

## Why the loop cannot satisfy it

The diagnosis is SCR-002 of `slim-the-docker-tier`
(`openspec/changes/slim-the-docker-tier/scr/002-a-dev-only-path-dependency-rehashes-every-project.md`):
`gatehouse` is a dev and test, `runtime: false` path dependency of 25 of
the 26 projects, so a gatehouse diff reruns both steps on 25 projects,
while Sobelow reads no dependency and Boundary reads such a dependency
only through what `mix.exs` evaluates and what `lib` names. The owner
accepted that SCR on 2026-11-16 (commit 2b48f2c8a). The same day
de9d925fd moved `testing/FR-1125` and its task into this change, so the
accepted edit was applied to a change that no longer holds the
requirement, and this change still carries the old text.

## Fault layer

Spec

## Proposed replacement

> `boundary.packages` and `sobelow` SHALL record a project as passed in
> the pass store under a hash of its inputs, and SHALL skip, printing it
> as passed on that hash, a project whose hash has a recorded pass. For
> `sobelow` the inputs SHALL be the project's files outside `test/`,
> `deps/` and `_build/`, the step's configuration and the tool's version.
> For `boundary.packages` they SHALL be those, the lock, and the files of
> each path dependency the project compiles against at runtime; a path
> dependency declared `only: [:dev, :test]` with `runtime: false` SHALL
> enter only through the files the project's `mix.exs` evaluates from it
> and the files of its modules the project's `lib` names. A project with
> an input that cannot be hashed, or whose dependency declarations cannot
> be read, SHALL be run.

New scenarios `testing/FR-1125/S4` (a dev-only dependency changed) and
`testing/FR-1125/S5` (sobelow ignores dependencies), as SCR-002 words
them. `testing/FR-1289` and `testing/FR-1290` keep "the project hash of
`testing/FR-1125`", which then means the `boundary.packages` inputs.

## Behavior change?

**YES**

As SCR-002 of `slim-the-docker-tier` states: fewer projects run on a
dependency diff.

## Blast radius

coupled
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml (two scenarios added under `testing/FR-1125`)
- [x] specs/testing/spec.md (`testing/FR-1125` body, S4 and S5)
- [x] tasks.md (task 2.0)
- [x] design.md (D9) and proposal.md
- [ ] tests for `testing/FR-1125/S1` to `S5`

## Alternatives considered

- Leave the accepted text in `slim-the-docker-tier` only. Rejected: that
  change no longer holds `testing/FR-1125`, so the text that is built and
  archived would be the old one.

## Decision

By: person (owner)
Date: 2026-11-16
Rationale: accepted as SCR-002 of `slim-the-docker-tier` (commit 2b48f2c8a); this SCR carries that decision to the change that holds `testing/FR-1125` since de9d925fd.
