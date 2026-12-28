# SCR-001: a branch that merged main holds what main landed

Status: accepted

Recommended: accept; read a branch's own commits, and let a clean merge of `main` stand among landed commits.

## Trigger

Signature: false claims
Criterion: `coding-loop/FR-613`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

"whose `openspec/changes/<C>/tasks.md` differs between the branch's merge base
with `main` and its tip", and "each commit between `main` and the tip is a
commit without a merge whose patch `main` holds".

## Why the loop cannot satisfy it

After `main` and a lane merged each other, git has several merge bases, and a
diff from one of them lists what `main` landed meanwhile. On 2026-12-28 the
branch `lane/rs30a-b` of RESHER, with one landed commit, held seven other
changes for six hours. A lane that merged `main` once also never counted as
landed, though `main` held each of its commits.

## Fault layer

Spec

## Proposed replacement

The branch holds the changes whose `tasks.md` a commit of `main..tip` other
than a merge changes. A merge among the landed commits is allowed when it adds
no edit of its own (`git log --merges --remerge-diff` prints nothing). New
scenario `coding-loop/FR-613/S5`.

## Behavior change?

**YES**

Fewer false holds: a landed or merged branch no longer stops other changes.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] specs/coding-loop/spec.md
- [ ] contract.yaml (`coding-loop/FR-613/S5`; S4 is not in it either)
- [x] test for `coding-loop/FR-613/S5`

## Alternatives considered

- Diff from each merge base and intersect: rejected, more git calls for the same answer.

## Decision

By: orchestrator (standing permission 12; contained change of the platform)
Date: 2026-12-28
Rationale: the hold protects work in flight; what `main` already holds is not in flight.
