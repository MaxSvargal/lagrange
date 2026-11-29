# SCR-001: coding-loop/FR-521 keeps an `N tasks:` subject that FR-237 S11 replaces

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

Recommended: accept; a commit of several tasks with no subject given takes the change's title and `<first id> to <last id>`, as `coding-loop/FR-237/S11` of fix-three-product-lane-tooling-defects-found-on-1115 (its accepted SCR-002) says, and FR-521/S1 checks that subject.

<!-- Written by the agent implementing fix-three-product-lane-tooling-defects-found-on-1115 task 1.1. -->

## Trigger

Signature: spec-conflict
Criterion: `coding-loop/FR-521`
Iterations affected: task 1.1 of fix-three-product-lane-tooling-defects-found-on-1115 (S11 not built)
Cost to date on this criterion: $0.00

## Current text

> With one such task the subject SHALL be that task's subject under
> `coding-loop/FR-237`; with more, it SHALL be `N tasks: ` and the first
> task's subject, cut at a word boundary so the whole subject is at most
> 50 characters.

and S1:

> a subject that starts `3 tasks: ` and is at most 50 characters

## Why the loop cannot satisfy it

SCR-002 of fix-three-product-lane-tooling-defects-found-on-1115, accepted
on 2026-11-19, rewrites `coding-loop/FR-237`: "A commit of several tasks
SHALL take the title followed by `<first id> to <last id>`", with S11
"the subject is `Pace calls per connection 1.1 to 2.1`". FR-521/S1 asks
for a subject that starts `3 tasks: `. No subject meets both. SCR-002
names only `coding-loop` FR-237 in its blast radius and did not list
FR-521 for regeneration.

Until this is decided, task 1.1 builds FR-521 as written: with several
tasks the subject is `N tasks: ` and the first task's FR-237 subject
(title and first id), never the task text. S11 has no test.

## Fault layer

Spec

Two approved texts in two open changes give the same commit two subjects.

## Proposed replacement

> With one such task the subject SHALL be that task's subject under
> `coding-loop/FR-237`; with more, it SHALL be the several-task subject of
> `coding-loop/FR-237`: a subject given by `--subject`, else the change's
> title followed by `<first id> to <last id>`, at most 50 characters.

S1's THEN:

> one commit is made whose message holds one `Change:` trailer, the
> `Task:` trailers 1.1, 1.2 and 2.1 in that order, and the subject
> `Add a profile reader 1.1 to 2.1`

## Behavior change?

**YES**

A `--ticked` commit of several tasks with no subject given is subjected
`<title> <first> to <last>` instead of `N tasks: <first subject>`. One
task, and every given subject, are unchanged.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] specs/coding-loop/spec.md of make-the-commit-the-gate: the replacement above and S1
- [ ] packages/gatehouse_openspec/test/task_commit_test.exs: FR-521/S1 checks the new subject; FR-237/S11 is written
- [ ] `Gatehouse.OpenSpec.TaskCommit`: the several-task subject

## Alternatives considered

- Keep `N tasks: ` and drop FR-237/S11. Rejected: `3 tasks: Pace calls per
  connection 1.1` names only the first task, and the owner chose S11.
- `N tasks: <title> <first> to <last>`. Rejected: over 50 characters for
  most change names, so the title is cut to a stub.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended; FR-521 here still asks for an N tasks: subject while the accepted SCR-002 of fix-three-product-lane-tooling-defects-found-on-1115 gives FR-237 the title and id range, and task_commit.ex still writes N tasks:, so FR-521 and S1 name FR-237's several-task subject and task 5.4 changes the code and the S1 test.
