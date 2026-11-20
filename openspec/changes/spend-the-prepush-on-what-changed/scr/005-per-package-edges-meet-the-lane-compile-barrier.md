# SCR-005: per-package suite edges meet the lane compile barrier of `testing/FR-1229`

Status: accepted

Recommended: accept option A. Design D10 gains three decisions: a compile wait per lane directory, a build registry opened before the suites step starts, and a `stage_needs/2` that no longer lists a writer that reports per package. No requirement text changes.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: design-gap
Criterion: `testing/FR-1124/S1`, `testing/FR-1124/S2`
Iterations affected: 1 (task 2.4, lane `lane/speed-step-keys`, 2026-11-19)
Cost to date on this criterion: $0.00

## Current text

Design D10 (this change):

> `boundary.packages` already compiles packages side by side; it now
> publishes "package P done" as each finishes, and a lane for package P
> starts once `compile` and the writers' work on P and its in-repo path
> dependencies are done.

`testing/FR-1229` (approved, `openspec/specs/testing/spec.md`):

> The lane runner SHALL compile, in the test env, each directory its lanes
> run in once before the first lane of that directory starts [...]

## Why the loop cannot satisfy it

1. `Gatehouse.Tests.Lanes.run/3` calls `compile_lane_dirs/4` before any
   lane starts. That function compiles every lane directory of the run
   and raises when any one fails. So no lane starts before every
   directory has compiled, and that includes the directories whose
   packages a writer is still building. A per-package edge in the gate
   cannot start A's lane while B is still compiling, so S1 stays red.
   D10 says nothing about this barrier. `testing/FR-1229`'s text ("before
   the first lane of that directory starts") allows a wait per
   directory, but the code has only the barrier.
2. D10 does not say how a lane learns which writers it must wait for.
   Suppose a writer publishes "P done" only once it has started. Then a
   lane that starts before that writer has started sees no pending work
   on P and starts over a build that is about to be written. That is the
   race D10's "Could miss" names.
3. `stage_needs/2` (`ops/lib/gates.ex`) gives the suites step
   `[@compile_step | @build_writers]`. While `boundary.packages` stays in
   that list, the suites step cannot start before it ends, whatever the
   lanes do.

## Fault layer

Design

## Proposed replacement

Option A (recommended): amend D10 with three decisions.

- D10a, a compile wait per directory. `compile_lane_dirs/4` compiles a
  lane directory once that directory's packages are ready in the build
  registry. It compiles each directory before that directory's first
  lane starts, and lanes of directories that are ready start without
  waiting for the others. A directory whose compile fails starts none
  of its lanes and fails the run with its output. This is unchanged
  for that directory, as `testing/FR-1229/S4` requires. Lanes of other
  directories that have already started run to their end.
- D10b, a build registry for the whole VM
  (`Gatehouse.Tests.BuildRegistry`). The gate opens it before the suites
  step or any writer starts. When it opens, it lists each writer that
  reports per package and the packages that writer will build. A writer
  marks each package done or failed as it finishes. A writer that skips
  a package on its hash (D9) marks it done at once. A writer that ends
  marks every package it still holds: done if it passed, failed
  otherwise. A lane directory is ready when every listed writer has
  marked its package and the package's in-repo path dependencies done.
  If any of those is marked failed, the directory starts no lane. A run
  that opens no registry waits for nothing: a precommit, a person's
  `mix test.affected`, or the fallback of a lane whose package graph
  cannot be read, which waits for the whole step.
- D10c, needs. `stage_needs/2` gives the suites step `compile` plus each
  build writer that does not report per package. `boundary.packages`
  reports per package and leaves the list. `packages compile alone`,
  `gettext` and `ash_codegen` stay until each of them reports through
  the registry.

Option B: keep the barrier. Only narrow `stage_needs/2`, so the suites
step starts once `compile` is done, and `compile_lane_dirs/4` waits for
the whole registry before it compiles. S1 then stays red: A's lane still
waits for B. Most of D10's saving is lost.

## Behavior change?

NO. `testing/FR-1124` and `testing/FR-1229` keep their text, and the
design now says how both hold at once.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] design.md (D10, the three decisions above)
- [x] tasks.md (task 2.4 names the registry, the compile wait and the needs)
- [ ] specs/testing/spec.md (no text change)

## Alternatives considered

- Option B above.
- Lanes that compile their own directory with no shared compile.
  Rejected: this breaks the consolidated-protocol guarantee of
  `testing/FR-1229/S3`.

## Decision

By: orchestrator (standing permission 13, on the owner's behalf)
Date: 2026-11-19
Rationale: option A, with the three points the lane named; logged in the orchestrator's decisions.tsv.
