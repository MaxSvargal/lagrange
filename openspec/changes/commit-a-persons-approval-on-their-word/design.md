## Context

`readonly` refused an agent's commit of an approved `contract.yaml` and its
fix line said only "ask a person". `verification/FR-9121` already passes a
path whose every change in the range is a person commit
(`Gatehouse.Ceilings.by_person/3`) once `.gatehouse.exs` lists the person
under `persons:`. This change names the operator there, adds the approval
scenarios over that pass, and makes the refusal name the approve task.

## Forward review

### Related changes

- `pass-a-readonly-path-only-persons-changed` (`verification/FR-9121`):
  required; supplies the person-commit pass this change relies on.
- `verification/FR-1342` (archived): drafts pass by status; approved
  contracts pass by approval commits.

### Options

Two-way door: one config entry and one fix line. Rejected: a second approval-only pass in `Readonly` beside
`by_person/3`, which would duplicate the author and `persons:` checks.

### Load and time budget

None added: `by_person/3` already walks the range once per run.

### Complexity

Unchanged; one `persons:` entry.

### Resource bounds

No new process, file or table.

### Recursion and re-entry

`mix gatehouse.openspec.approve --commit` commits through git directly, so
the step it opens does not run inside it.

### Failure and degraded mode

With no `persons:` the pass finds nothing and `readonly` refuses as before;
the refusal names the approve task.

### Security and tenancy

An approval passes only when its `Person:` trailer is its author and that
address is in `persons:` at the base, so a range cannot add its own
approver. An agent runs the task only on the person's explicit word.

### Public interface

The fix line of `Gatehouse.Steps.step(:readonly)` and one `.gatehouse.exs`
key.

### Observability

The approval commit carries `Approved-By`, `Approval-Rule` and `Person`
trailers in git history.

### Second and third step

Products name their operators under `persons:` in their own
`.gatehouse.exs`.
