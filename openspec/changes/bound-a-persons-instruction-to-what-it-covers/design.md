## Context

`name-the-platform-path-in-every-refusal` added `mix gatehouse.instruct`
so that an agent can record a person's word on their explicit say. The
review found that the bounds stop at the trailers. This change ties each
person commit to the paths its own words name.

## D1. Instruct commits what it covers

Before committing, `Instruct.record/4` reads `git diff --cached
--name-only`.

- Every staged path must match a `--covers` glob (`Gatehouse.Glob.match?/2`).
- No glob may match `openspec/changes/*/contract.yaml` or
  `openspec/specs/**`.

An empty index stays allowed. An instruction may cover test rewrites
made in earlier commits of the range, which `test_integrity` reads
through `Base.instruction/3`. The commit still bypasses hooks, because
the step it would open is the one being instructed.

## D2. Author and persons on every person commit

`Base.instruction/3` and `Base.person_commit/3` add the author email to
their log format (`%ae`). An entry counts only when:

- `Person.email(person) == author`, and
- that email is in `Ceilings.persons(root, ref)`.

This is the check `Ceilings.person?/2` already makes, moved into one
shared function that all three call.

## D3. One rule per person commit in `by_person/3`

`walk/2` already reads trailers. `person?/2` becomes `opens?(commit,
rel, persons)`:

| Trailer | Opens `rel` when |
|---|---|
| `Approval-Rule: instruction` | a `Covers:` glob matches `rel` |
| `Approval-Rule: by-name` | `rel` is under `openspec/changes/<name>/` and the commit changes that directory |
| `Ceiling-Raise: NAME …` | `rel` is the ceiling file the commit changes |
| anything else | never |

## D4. The commit-msg rule

`MessageCheck.text/1` adds the finding `approved_by_by_hand` for a
message with a line `Approved-By:`. The fix names `mix
gatehouse.openspec.approve CHANGE --commit`, `mix gatehouse.instruct`
and `mix gatehouse.ceiling.raise`. The tasks bypass the hook, so they
are unaffected.

## Forward review

### Related changes

- `name-the-platform-path-in-every-refusal` (`verification/FR-9135`):
  required; this change narrows its task.
- `commit-a-persons-approval-on-their-word` (`verification/FR-9128`):
  its scenarios must still pass under D3.
- `pass-a-readonly-path-only-persons-changed` (`verification/FR-9121`):
  the pass D3 narrows.

### Options

Two-way door: each check is local to one function and reverts alone.
Rejected: signing person commits with an SSH key. That needs key
distribution to every operator and host, while the author and the
`persons:` list at the base already stop a branch from approving itself.

### Load and time budget

One `git diff --cached` per instruct run. Plus `%ae` in two existing
`git log` calls. No extra walks.

### Complexity

Linear in the commits of the range, as before.

### Resource bounds

No new process, file or table.

### Recursion and re-entry

The person tasks still commit with hooks off, so D4 never sees their
messages.

### Failure and degraded mode

With no `persons:`, nothing passes by a person, as before. A refused
instruct leaves the index as it was.

### Security and tenancy

A person commit opens only what its words name, and only when its
author is listed at the base.

### Public interface

The refusals of `mix gatehouse.instruct`, the `approved_by_by_hand`
commit-msg finding, and the narrower `by_person/3`.
`GATEHOUSE_PERSON_TASK=1` marks a person task's own commit and is
declared in `Gatehouse.Config`'s knob table.

### Observability

Each refusal names the path and the glob that did not cover it.

### Second and third step

Products that list `persons:` get the same bounds with no change of
their own.
