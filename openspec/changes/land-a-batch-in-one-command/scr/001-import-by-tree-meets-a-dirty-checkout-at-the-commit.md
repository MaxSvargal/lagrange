# SCR-001: `testing/FR-1233` and `testing/FR-1111/S3` disagree on a dirty checkout at the commit

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

## Trigger

Signature: contradiction
Criterion: `testing/FR-1233`, `testing/FR-1111/S3`
Iterations affected: 1 (task 1.1)
Cost to date on this criterion: $0.00

## Current text

`testing/FR-1233` (this change, ADDED): the import "SHALL record the remote
pass for COMMIT when the remote row's tree equals the tree of COMMIT as git
stores it, whatever the caller's checkout holds".

`testing/FR-1111` (living spec): the import appends the row "only when the
remote row's tree equals the local tree of `commit` and the local tree has
no tracked change at that commit", and its scenario S3: "GIVEN a tracked
file changed since C ... THEN it exits 1 before reading the remote and
writes nothing".

## Why the loop cannot satisfy it

The change adds `testing/FR-1233` and modifies nothing, so `testing/FR-1111`
stays in force. For a checkout that sits at C with a tracked edit, FR-1233
says record and FR-1111/S3 says refuse. Both scenario sets cannot hold for
that one case; the lane may not edit either requirement.

## Fault layer

Spec

## What the lane did

`Gatehouse.PassImport.import_pass/5` reads the clean state only when the
checkout's `HEAD` is C: a dirty checkout at C is refused (FR-1111/S3), a
checkout anywhere else is never read (FR-1233/S1). Both scenario sets pass.
The landing imports into the caller's checkout, which is not at the batch
head, so the landing does not meet the refused case.

## Proposed replacement

Add a MODIFIED block for `testing/FR-1111` to this change's
`specs/testing/spec.md` that drops the clean-tree clause and scenario S3:

> ... only when the remote row's tree equals the tree of `commit`. It SHALL
> otherwise exit 1 naming the reason (no row for the commit, a tree
> mismatch, or the failed ssh read) and write nothing. ...

Then `import_pass/5` drops `check_clean/3` and the test of FR-1111/S3 goes
with a `Test-Rewrite:` trailer.

## Behavior change?

**YES**

A dirty checkout at C would take C's pass. The pass is a claim about C's
tree, which the edit does not change, so nothing it guards is weakened.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] `specs/testing/spec.md` (MODIFIED `testing/FR-1111`)
- [ ] `packages/gatehouse/lib/gatehouse/pass_import.ex`, `packages/gatehouse/test/gatehouse/pass_import_test.exs`
- [ ] none of contract.yaml or tasks.md

## Alternatives considered

- Narrow FR-1233 to "a checkout that is not at COMMIT". Keeps the guard
  for a case no landing reaches; rejected as text that protects nothing.
- Keep the lane's reconciliation. Works, but leaves two requirements that
  read as contradicting each other.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; the approved record-one-verdict-per-tree REMOVES testing/FR-1111 (every worktree reads one store keyed by tree, gates/FR-049), so the contradiction ends when it archives; a MODIFIED FR-1111 here would collide with that removal, and until then import_pass/5 meets both scenario sets as the lane left it.
Superseded-by: change record-one-verdict-per-tree
