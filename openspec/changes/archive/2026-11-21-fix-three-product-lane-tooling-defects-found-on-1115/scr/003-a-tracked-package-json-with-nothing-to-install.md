# SCR-003: every tracked package.json without node_modules refuses every Lagrange hand-back

Status: accepted

Recommended: accept; the refusal covers only the directories a lane's setup installs (`assets`, as `Gatehouse.OpenSpec.LaneNew.node_modules/3` does), and every other `node_modules` beside a tracked `package.json` is cloned when the lane holds it and skipped when it does not.

<!-- Written by the agent implementing task 2.1 of this change, 2026-11-19. -->

## Trigger

Signature: infeasible-as-written
Criterion: `testing/FR-1295`
Iterations affected: task 2.1 of this change, before its first commit
Cost to date on this criterion: $0.00

## Current text

> When such a `package.json` has no `node_modules` beside it in
> the lane, the hand-back SHALL exit non-zero before the merge with one
> finding naming the lane's directory and saying the lane's setup installs
> it, and SHALL run no check.

## Why the loop cannot satisfy it

MEASURED 2026-11-19 in this lane: Lagrange tracks
`packages/live_optimistic/assets/js/package.json` (no dependencies, so
nothing ever installs a `node_modules` there) and
`packages/lagrange_browser/priv/template-recorder/package.json` (a
recorder run by hand; no gate needs its `node_modules`). Neither has a
`node_modules` in this lane or in the main checkout. Built as written,
`mix gatehouse.handback` refuses every Lagrange lane, this one included,
and no lane's setup installs either directory, so the finding's advice
("the lane's setup installs it") is false for them.

## Fault layer

Spec

The requirement ties the refusal to every tracked `package.json`, but the
defect it fixes is the one directory a lane's setup installs and a gate
reads (RESHER's `assets`).

## Proposed replacement

> `mix gatehouse.handback` SHALL clone into the throwaway worktree of
> `testing/FR-1034`, at the same relative path and the same way it clones
> `deps`, each `node_modules` directory of the lane's checkout that sits
> beside a `package.json` the lane tracks, before it runs the whole-tree
> checks. When the lane tracks `assets/package.json`, the directory a
> lane's setup installs, and has no `assets/node_modules`, the hand-back
> SHALL exit non-zero before the merge with one finding naming `assets`
> and saying the lane's setup installs it, and SHALL run no check. A
> tracked `package.json` elsewhere without `node_modules` beside it SHALL
> be skipped.

Scenarios S1 to S3 are unchanged; they hold under both texts.

## Behavior change?

**NO**

No hand-back refuses today on a missing `node_modules`; the replacement
narrows a refusal not yet built to the directory the scenarios name.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] specs/gates/spec.md: the replacement above for `testing/FR-1295`
- [x] design.md: D3 names `assets` as the one directory refused
- [x] tasks.md: none; task 2.1's tests and fault injections stand

## Alternatives considered

- B: refuse for a `package.json` that declares `dependencies` or
  `devDependencies`. Rejected: the template recorder declares them, no
  gate reads them, and Lagrange hand-backs still refuse.
- C: a `.gatehouse.exs` key `handback: [node_modules: DIRS]`, default
  `["assets"]`. Not adopted now: no product needs another directory; it
  can be added when one does.
- D: never refuse, only clone. Rejected: RESHER's preflight then fails in
  the trial worktree with a less direct message, the defect this change
  fixes.

## Decision

By: person (orchestrator, standing permissions 12 and 13)
Date: 2026-11-19
Rationale: accepted as recommended; only `assets`, the directory a lane's setup installs, refuses a hand-back, so the two Lagrange package.json files with nothing to install no longer refuse every Lagrange lane. S1 to S3 unchanged; task 2.1 built this text. Blast radius contained.
