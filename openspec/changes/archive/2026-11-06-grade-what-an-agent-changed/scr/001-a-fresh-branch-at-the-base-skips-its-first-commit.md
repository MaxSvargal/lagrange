# SCR-001: `verification/FR-1003` skips the checks on a new branch's first commit

Recommended: accept the proposed text: a named branch at the base commit is checked; the code already follows it and S5 passes under both texts.

Status: decided
Decision: accepted as proposed (owner, 2026-11-05); see `## Decision`.

## Trigger

Signature: contradiction
Criterion: `verification/FR-1003`
Iterations affected: 1 (task 1.1)
Cost to date on this criterion: $0.00

## Current text

> When the current branch is the base branch,
> or HEAD is the base commit, the read-only, task-ledger and test-integrity
> steps SHALL end `skipped` and say why.

## Why the loop cannot satisfy it

A branch cut from the base has HEAD at the base commit until its first
commit. Its first `mix precommit` therefore runs while "HEAD is the base
commit". Read as written, the read-only, task-ledger and test-integrity
steps end `skipped` on that commit. An agent's first commit on a new branch
would then pass with a changed `.gatehouse.exs`, a deleted task or fewer
assertions. This is the hole the requirement exists to close.

The design's own decision reads narrower: "A detached HEAD equal to the
base is the same case." The tests drove the wider text first. All of
`TestIntegrity`'s scenarios, which run on a work branch cut from `main`
with uncommitted changes, ended `skipped` with "HEAD is the base main".

`Gatehouse.Base.skip/2` now follows the design. It skips on the base branch
and on a detached HEAD at the base commit, and it checks a named branch at
the base commit.

## Fault layer

Spec

The requirement's text is wider than the decision it records, and the
wider reading defeats the requirement.

## Proposed replacement

> When the current branch is the base branch, or HEAD is detached at the
> base commit, the read-only, task-ledger and test-integrity steps SHALL
> end `skipped` and say why. A named branch at the base commit is checked.

## Behavior change?

**YES**

On a named branch other than the base with no commit of its own, the three
steps check the diff and do not skip. The owner decides. The code follows
the proposed text until then, and `verification/FR-1003/S5` passes under
both texts.

## Blast radius

contained
Capabilities affected: verification

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/verification/spec.md (the sentence above)
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `verification/FR-1003/S5`, which pass under both texts

## Alternatives considered

- Keep the text and skip on any HEAD at the base commit. Rejected:
  every new branch's first agent commit passes all three checks unread.
- Skip only when the diff against the merge base is empty. Rejected: on
  the base branch the diff is what is staged, and the person or loop
  merging there is the one S5 exempts. Emptiness does not tell a merge on
  the base apart from work on a branch.

## Decision

Decided 2026-11-05: accepted as proposed (owner, 2026-11-05). The text
narrows to the design: the three steps skip on the base branch and on a
detached HEAD at the base commit, and a named work branch at the base
commit is checked. Applied to `specs/verification/spec.md`
(`verification/FR-1003`'s base sentence). `Gatehouse.Base.skip/2`
already behaves so (task 1.1), and `verification/FR-1003/S5` passes
under both texts; no contract or task changes.
