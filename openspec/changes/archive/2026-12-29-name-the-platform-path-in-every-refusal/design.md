## Context

An agent reads a refusal's fix line and the skills it was given. When a
fix says "a person" with no command, the agent either stops or works
around the step. Two of the person's acts already have tasks
(`mix gatehouse.openspec.approve --commit`, `mix gatehouse.ceiling.raise`);
one, the instruction commit `Gatehouse.Base.instruction/3` reads, has
none.

## Forward review

### Related changes

- `commit-a-persons-approval-on-their-word` (`verification/FR-9128`):
  named the approve task in `readonly`'s fix; this change does the same
  for every other step.
- `verification/FR-9121` (`pass-a-readonly-path-only-persons-changed`):
  the person-commit pass the new task's commits are read under.

### Options

Two-way door: fix texts, one mix task and one document. Rejected: a
skill section listing the paths, which an agent loads only with the skill,
while a refusal reaches every agent that hits the step.

### Load and time budget

The new test reads the step table and one TSV once; the task runs one
`git commit`. None on any gate run.

### Complexity

One mix task of about 60 lines over `git`; five edited strings.

### Resource bounds

No process, table or file beyond one commit object per run.

### Recursion and re-entry

The task commits with `core.hooksPath=/dev/null` and `--no-verify`, so
no commit hook runs inside it.

### Failure and degraded mode

Outside a repository, or with no git author, the task exits non-zero and
writes nothing.

### Security and tenancy

The task refuses for `agent` and `runner` actors and for an author not in
`persons:`, as `mix gatehouse.ceiling.raise` does; what it commits passes
`readonly` only through `by_person/3`, which reads `persons:` at the base.
An instruction is honoured only through `Gatehouse.Base.instruction/3`,
whose trailers this change does not alter; an agent runs the task only on
the person's explicit word in the conversation.

### Public interface

`mix gatehouse.instruct --covers GLOBS --words TEXT`, and the fix texts.

### Observability

The commit's trailers in git history name the person, the words and the
paths.

### Second and third step

Products read `docs/agents/platform-paths.md` through the skills; a later
step may print the table in `mix gatehouse.brief`.
