## Context

`Lagrange.Loop.Rehearsal` (`coding-loop/FR-246`) runs a fixture change in a scratch repository to test the loop's own
accounting; it does not read the change it is named for. `Lagrange.Loop.Plan` prints the dry-run plan.
`coding-loop/FR-1972` forbids a real turn in any gate, land, finish, prepush or train.

## Decisions

- **D1. One turn, the first startable task.** It is the task whose fault stops the most work: every later task waits
  on it or follows it. A cheapest-model turn bounded by the task's `{tokens:}` keeps the cost to one small turn per
  change.
- **D2. The turn judges, it does not code.** Its prompt is the task's real prompt plus the instruction to answer
  `doable` or `not_doable` with `file:line - reason` per spec line it cannot meet, and to write nothing. The work is
  discarded with the scratch worktree.
- **D3. The record is keyed by the text.** The hash covers `proposal.md`, `design.md`, `tasks.md` and `specs/`; an
  edit after the rehearsal makes the record stale and approval asks for a new one.
- **D4. Approval reads, never runs.** The approve task reads the record through the settings' reader, so
  `gatehouse_openspec` stays free of the loop and no approval waits on an agent account.
- **D5. A `not_doable` answer is a spec fix, not an SCR.** The draft is still the author's to edit.

## Risks / Trade-offs

- [A cheap model calls a doable task not doable] -> the finding names the line; the author can disagree by sharpening
  the line and rehearsing again, which costs one more turn.
- [Cost] -> one turn per approved change; 750 approved changes over the repository's life is well under a day of one
  seat.

## Evidence

MEASURED 2026-12-06 by the orchestrator (brief of lane lgconveyor-1206): RESHER holds 760 SCR files in open changes
and made 143 commits about SCRs or change requests in 7 days; approval requires neither `rehearse` nor
`run --dry-run`.

MEASURED 2026-12-06 by lane lgconveyor-1206 in this repository at `baca39ef6`: `openspec/specs/coding-loop/spec.md`
holds `coding-loop/FR-1972` (no gate, land, finish, prepush or train starts a real turn) and `coding-loop/FR-246` (a
rehearsal runs a one-task fixture change in a scratch repository); 110 open changes hold an `scr/` directory.

## Forward review

### Related changes

- Builds on `check-a-change-ready-before-it-is-approved` and `rehearse-a-change-on-the-loop-host`
  (`coding-loop/FR-473`). Keeps `coding-loop/FR-1972`. Reduces the SCRs `let-an-accepted-scr-rewrite-the-task-it-covers`
  handles.

### Options

Two-way door: with no `approval_record:` reader set, approval behaves as today.

### Load and time budget

One cheapest-model turn bounded by the task's `{tokens:}` and one dry-run plan per change; a few minutes of wall time.

### Complexity

O(1) turns per change.

### Resource bounds

One scratch worktree, removed at the end; one record file.

### Recursion and re-entry

A rerun overwrites the record; the hash keys it to the text.

### Failure and degraded mode

A turn that fails or runs out of tokens writes no record, so approval stays refused with `approve.unrehearsed` and
the output names the failure.

### Security and tenancy

The turn runs with the loop's signed-in account in a scratch worktree with no push remote.

### Public interface

`mix lagrange.loop rehearse CHANGE --approval [--on HOST]`, file `approval-rehearsal.txt`, setting
`openspec: [approval_record:]`, refusals `approve.unrehearsed` and `approve.not_doable`.

### Observability

The record holds model, tokens and verdict; `metrics` can sum rehearsal tokens per day.

### Second and third step

Rehearse more than the first task when the first turn's verdict is uncertain.
