# SCR-001: the build check this change edits moved out of `Lagrange.Loop.Ready` by `coding-loop/FR-833`

Status: accepted

Recommended: accept; tasks 2.1 and 2.2 edit the build part of `Gatehouse.OpenSpec.WorktreeReady.check/2` (gatehouse_openspec), which `Lagrange.Loop.Ready.check/2` now calls, and the proposal's and design's citations of the old `ready.ex` lines are pinned at main 61469e52a.

## Trigger

Signature: spec-gap
Criterion: coding-loop/FR-821
Iterations affected: 0
Cost to date on this criterion: one `mix openspec.check` red at `citations` (lane landfix-1125, 2026-11-25)

## Current text

> 2. `Lagrange.Loop.Ready.check/2` refuses the run for any finding of
>    `Gatehouse.OpenSpec.Warm.check/1`
>    (`packages/lagrange_loop/lib/lagrange/loop/ready.ex:62-66`).

and design.md, `## Evidence`: "`packages/lagrange_loop/lib/lagrange/loop/ready.ex:25-66`: `check/2` runs disk, deps and `build/1`; `build/1` refuses on any finding." Tasks 2.1 and 2.2 name `packages/lagrange_loop/lib/lagrange/loop/ready.ex -- build/1` as the code their faults go into.

## Why the loop cannot satisfy it

`admit-trains-and-lane-worktrees-by-their-lock` (approved, `coding-loop/FR-833`) moves the lock and build part of `Lagrange.Loop.Ready` into gatehouse_openspec, task 1.1, built on lane/landfix-1125: `Lagrange.Loop.Ready` keeps its disk check and calls `Gatehouse.OpenSpec.WorktreeReady.check/2`, and `deps/2`, `loadpaths/2` and `build/1` are gone from `ready.ex` (32 lines). The citations above then point past the file's end, so `citations` of `mix openspec.check` is red, and the `build/1` the faults name no longer exists there. The behaviour this change asks for (warnings for `:no_shared_object`, a refusal for `:dangling`) is unchanged; only where it is built moves.

## Fault layer

Spec

## Proposed replacement

- proposal.md and design.md: the two citations become `lagrange@61469e52a:packages/lagrange_loop/lib/lagrange/loop/ready.ex:62-66` and `lagrange@61469e52a:packages/lagrange_loop/lib/lagrange/loop/ready.ex:25-66` (a pinned citation, not resolved against the tree), plus one sentence: "since `coding-loop/FR-833` the build part is `Gatehouse.OpenSpec.WorktreeReady.check/2`".
- tasks.md 2.1 and 2.2: the fault goes into `packages/gatehouse_openspec/lib/gatehouse/open_spec/worktree_ready.ex` (the build part), and `Lagrange.Loop.Ready.check/2` returns the warnings that part reports; the test file and scenarios stay.

## Behavior change?

**NO**

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] proposal.md and design.md (the pinned citations; the patch `04-pin-citations-of-the-moved-ready-check.patch` of lane landfix-1125 carries them)
- [ ] tasks.md 2.1 and 2.2 (the module the faults go into)

## Alternatives considered

- Keep `build/1` in `Lagrange.Loop.Ready` beside the shared check. Rejected: `coding-loop/FR-833/S3` reads `ready.ex` and requires one check, and a second copy is what that scenario's oracle catches.
- Pad `ready.ex` to its old length. Rejected: it hides a stale citation instead of fixing it.

## Decision

By: orchestrator (on the owner's behalf, standing grant 13)
Date: 2026-12-03
Rationale: Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: accepted as recommended; tasks 2.1 and 2.2 put their faults into the build part of `Gatehouse.OpenSpec.WorktreeReady.check/2`, the citations stay pinned at 61469e52a, and the proposal gains the FR-833 sentence by the patch `lgasks-1203-keep-a-red-runs-log-and-refuse-only-unpassable-faults.patch`. Reason: the behaviour is unchanged and only the place it is built moved, so the tasks must name the module that exists.
