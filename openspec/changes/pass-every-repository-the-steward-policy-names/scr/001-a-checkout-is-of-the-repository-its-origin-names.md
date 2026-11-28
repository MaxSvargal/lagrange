# SCR-001: the checkout check of design D2 also reads the checkout's origin

Status: accepted

Recommended: accept; the code acts as proposed, and `coding-loop/FR-620/S4` cannot be met without it.

<!-- Written by a lane agent implementing task 1.1. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-620/S4` against design D2
Iterations affected: 1 (lane/fr620-1125)
Cost to date on this criterion: $0.00

## Current text

Design D2:

> The run checks `Repository.name(DIR/R) == R` before the pass; a missing directory or another repository's checkout is one escalation in R's digest (the digest is keyed by name, which `Repository.name/1` gives from the basename when the directory is not a checkout) and no pass.

## Why the loop cannot satisfy it

`Lagrange.Loop.Steward.Repository.name/1` is the base name of the main working tree. A directory `gamma` that is a clone of `beta` is a main working tree of its own, so its name is `gamma` and the check passes: the second case of S4 (a directory `gamma` that is a clone of `beta`) would get a pass. A plain directory that is no checkout passes too. And a worktree of `beta` at `DIR/gamma` has the name `beta`, so a digest keyed by the path's name would be `beta`'s.

## Proposed text

> The run checks that `DIR/R` is the top of a git checkout and that `Repository.name(DIR/R)` and, when it has an `origin`, the base name of that remote without `.git` are both R; else R gets one escalation in its own digest, opened by the name R, and no pass.

Consequence for task 3.1: a staged row's mirror has the base name of the row, as `/srv/git/resher.git` and row `resher` have today. A row whose mirror is named otherwise would be escalated, not passed.

## Interim

`Repository.checkout/2` and the `name` argument of `Digest.add/5` act as the proposed text says.

## Decision

By: person
Date: 2026-11-25
Rationale: accepted as proposed; S4's second case cannot be met by the name of a clone's own directory.
