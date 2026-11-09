# SCR-001: Boundary rewrites its view manifest on every compile, with the same bytes

Status: accepted

Recommended: allow `compile.boundary_view_v2` to be rewritten when its bytes do not change; every other file under `_build/test` keeps the rule.

## Trigger

Signature: contradiction
Criterion: `testing/FR-1053/S1`

## Current text

> it prints no `Consolidated` line, and no file under `_build/test` has a newer modification time than before the run

## Why the loop cannot satisfy it

The root alias in `mix.exs` (design D3) stops the 44 protocol consolidations and every other write but one: Boundary 0.12.0, the latest release, writes `.mix/compile.boundary_view_v2` in each of the 23 packages on every compile, whether or not anything was recompiled. The file's bytes are identical before and after (S1 compares their MD5). The write is in the dependency's compiler, and D2 keeps that compiler; the change may not patch `deps/`.

## Fault layer

Spec

The requirement names an outcome a dependency's unconditional write rules out; the code under this change has no write left to remove.

## Proposed replacement

> it prints no `Consolidated` line, and no file under `_build/test` has a newer modification time than before the run, except `compile.boundary_view_v2` files whose bytes are unchanged

## Behavior change?

**YES**

It relaxes the criterion for one file. What the requirement protects (no recompile, no reconsolidation, no changed build state) still holds; the file's timestamp moves.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] specs/testing/spec.md
- [x] tests for `testing/FR-1053/S1` (already assert the exception and the unchanged bytes)

## Alternatives considered

- An upstream Boundary change that skips the write when the view is unchanged. Worth filing; the scenario would stay red until a release, and the timing win is already here.
- Drop or condition the `:boundary` compiler in the path packages. Rejected by D2: it loses `boundary.packages`.
- Restore the file's old modification time after the compile. Rejected: it hides a real write instead of stating it.

## Decision

By: orchestrator
Date: 2026-11-09
Rationale: Accepted as proposed under perm 1 of
~/.claude/standing-permissions.md: the text narrows to the tests,
which already assert the exception and the unchanged bytes. Applied
to `specs/testing/spec.md` (`testing/FR-1053/S1`).
