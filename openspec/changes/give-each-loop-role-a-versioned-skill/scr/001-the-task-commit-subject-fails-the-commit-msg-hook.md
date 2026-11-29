# SCR-001: the task commit subject `CHANGE TASK: TEXT` fails this repository's commit-msg hook

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-145` (S1), against `.githooks/commit-msg` and `verification/FR-1100`
Iterations affected: 1 (task 2.1)
Cost to date on this criterion: $0.00

## Current text

> `mix gatehouse.openspec.task_commit CHANGE TASK` SHALL commit what is
> staged with the subject `CHANGE TASK: TEXT`, TEXT being the task's
> first line cut to 72 characters

and design D3: "The commit runs through git, so the hooks run."

## Why the loop cannot satisfy it

Task 2.1 is built as written: `Gatehouse.OpenSpec.TaskCommit.message/3`
writes `CHANGE TASK: TEXT` and the command commits through git with the
hooks. S1 and S2 pass over a fixture repository that has no hooks. In
this repository the same command can never commit:

- A change id is kebab-case, so the subject starts lowercase, and the
  hook refuses "subject starts lowercase; capitalise it".
- TEXT alone may hold 72 characters, so the subject runs to 72 plus the
  change id plus the task number. The subject of task 2.1 of this
  change is 123 characters, and the hook refuses "subject is 123
  characters; the limit is 72".
- A task line shorter than 72 characters ends in a period, which the
  hook refuses too.

Running `.githooks/commit-msg` on the message the function builds for
this change's task 2.1 exits 1 with the first two refusals.
`verification/FR-1100` (`remove-the-places-agents-get-stuck`) repairs
case and the final period, but it SHALL still refuse a subject over 72
characters, and capitalising the subject would change the change id
the subject is meant to carry. A lane that follows the lane protocol
therefore cannot commit a task, and `--no-verify` is forbidden.

## Fault layer

Spec

The requirement fixes a subject that the repository's own commit rules
(`docs/commit-conventions.md`, enforced by `.githooks/commit-msg`, both
read-only to the loop) refuse. No code can satisfy both.

## Proposed replacement

> `mix gatehouse.openspec.task_commit CHANGE TASK` SHALL commit what is
> staged with the subject TEXT, TEXT being the task's first line after
> its number, cut at the last word boundary that keeps it within 72
> characters, with one final period dropped, and the trailers
> `Change: CHANGE` and `Task: TASK`, followed by ...

The rest of FR-145 stays. S1's THEN is unchanged, since it compares the
commit with `message/3`; a new line in S1's THEN: "and the repository's
commit-msg hook accepts it".

## Behavior change?

**YES**

The subject no longer names the change and the task; they stay in the
`Change:` and `Task:` trailers, which every reader in the loop already
parses (the parity check of `coding-loop/FR-142` and the task ledger).
A person must decide.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `coding-loop/FR-145/S1`

## Alternatives considered

- `TASK TEXT` as the subject, cut to 72 (`2.1 Write the ...`): it starts
  with a digit, so the case check passes, and it keeps the task number
  in sight. Rejected as the recommendation because a bare number means
  nothing in `git log --oneline` without its change, and it shortens the
  room for TEXT for no reader the trailer does not already serve. It is
  the fallback if the owner wants the number in the subject.
- Exempt subjects matching `^[a-z0-9-]+ [0-9.]+: ` from the case and
  length checks in `.githooks/commit-msg`: rejected, because every log
  line of a task commit would run past 72 columns, which is what the
  convention exists to prevent, and `.githooks/` is protected.
- Commit with `--no-verify` inside the command: rejected, the hooks are
  the gate a lane may not skip.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept the TEXT-alone subject; the living coding-loop/FR-237 (archived fit-a-task-commit-subject-in-72) already fixes it and TaskCommit.message/4 writes it on main, so FR-145 and design D3 name FR-237's subject instead of CHANGE TASK: TEXT. S1 keeps its THEN: FR-237/S3 already grades the hook's acceptance.
