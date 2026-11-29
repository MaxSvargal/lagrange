## Why

`Gatehouse.SourceRules.TestIntegrity`
(`packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex`)
blocks an agent's diff that loses assertion lines in a test file
(line 174: "restore them, or have a person commit the rewrite") or
changes an existing test file while no implementation file changes
(line 190: "change the code it covers with it, or have a person commit
it"). It does not read which approved task the commit serves, so a lane
doing exactly what its approved task says is refused, and the only way
through is a person commit by hand (`Gatehouse.Base.person_commit/3`,
`packages/gatehouse/lib/gatehouse/base.ex:423`, reads only
`Approved-By: person` with `Approval-Rule: by-name`). Three lanes in two
days stopped on it (design.md, Evidence), and each stop took a person
away from approving specs to paste a patch, which stops autonomous
landing.

Two approved, unbuilt changes cover part of the ground:
`let-an-agent-rewrite-a-test-under-review` (`verification/FR-1044`) lets
an agent declare a rewrite in a `Test-Rewrite:` trailer and opens a
review item, and `accept-the-test-edits-a-change-declares`
(`verification/FR-1389`, `verification/FR-1390`) reads the change named
by the `Change:` trailer on the base and reports, not blocks, a finding
on a test file the change declares. This change builds on both and
closes four gaps they leave:

- FR-1389 reads the declaration of the whole change; its own open
  question asks for the `Task:` trailer to scope it, unanswered.
- FR-1389 lets a declared file lose any number of assertions: a task
  that says "shorten the setup of `x_test.exs`" also excuses deleting
  its failing test. The brief's guard (no path that lets a coder delete
  a failing test without an approved task that names it) needs the
  removal itself named.
- Neither names, in the refusal, the trailer that would pass, so a
  coder reads "have a person commit it" and stops.
- The train (the orchestrator's queue outside the repository) has no
  rule for when it may make the person-shaped commit itself, so today
  it asks a person every time or, worse, could forge the trailers.

## What Changes

- **A test edit the commit's approved task owns passes
  (`verification/FR-1596`).** A lane or loop commit whose `Change:` and
  `Task:` trailers name an approved change on the base and a task of it,
  and whose test edit lies in a file that task owns (the task's text
  names the path or a matching glob, a scenario id the task names has
  that file as its `test:` in the change's contract, or the change's
  `test_edits:` of FR-1389), passes `test_integrity` with its finding
  reported. The rule reads the trailers where the message exists: in
  `mix gatehouse.openspec.task_commit` before it commits, in the
  `commit-msg` hook, and in the gate over the lane's commits; every lane
  commit that touched the file must carry them. All of it is read from
  the base, never the diff.
- **A removal or weakening still needs the task to say so
  (`verification/FR-1597`).** A finding that a file loses assertion lines,
  or a deleted test file, passes only when the owning task carries a
  `{removes_tests: PATH}` tag or a sentence that names the path with a
  removal verb (remove, drop, delete). Otherwise it blocks as
  `verification/FR-1002` says, whatever FR-1389 declares. A weakening
  that passes opens the review item of `verification/FR-1044`.
- **The refusal names the trailer that would pass
  (`verification/FR-1598`).** Each blocking finding names the file, the
  approved tasks on the base that own it (at most three), the exact
  `Change:` and `Task:` trailers (or the `task_commit` command) that
  would pass it, and, for a weakening, the `removes_tests:` tag an SCR
  would add. "A person may commit it" comes last.
- **The train commits for a person only under a grant
  (`verification/FR-1599`).** A commit with a `Grant: ID` trailer passes
  `test_integrity` only when `ID` names an entry under
  `source_rules: [integrity: [grants: ...]]` of `.gatehouse.exs` on the
  base whose path globs, kind (`rewrite` or `removal`) and expiry cover
  the finding, and only for an actor that is not `agent`. A lane (actor
  `agent`) commit with a `Grant:` trailer is itself a blocking finding.
  The train never writes `Approved-By: person` or `Person:` trailers.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1596` to `verification/FR-1599`
  (added). They narrow the approved `verification/FR-1389` for
  weakening findings; see design.md, Open Questions.

## Non-Goals

- Implementing it: this is a draft.
- Editing approved specs, `contract.yaml` or the two approved changes
  above; the overlap with FR-1389 goes to the person as an open
  question with a recommended SCR.
- A self-declared exception: `Test-Rewrite:` of FR-1044 stays as it is,
  with its review item.
- Weakening the rule for a commit with no `Change:` trailer: judged as
  `verification/FR-1002` says.
- Granting anything: a grant is a person's entry in the person's file.

## Metric

- Lane or loop commits refused by `test_integrity` on a file their
  approved task owns, per 72 h: 3 between 2026-11-28 and 2026-11-29
  (design.md, Evidence). Target 0.
- Person commits made by hand only to pass `test_integrity`: 3 in the
  same window. Target 0 where the task names the edit or a grant covers
  it.
- Test removals that landed without a task naming them or a person:
  target 0, checked by `verification/FR-1597/S2` and `S3`.

## Impact

- `gatehouse`: `Gatehouse.SourceRules.TestIntegrity` (task scope, the
  removal tag, the refusal text, the `Grant:` trailer), `Gatehouse.Base`
  (trailers of the lane's commits), `.gatehouse.exs` `integrity:
  [grants:]` (read only; the entries are a person's).
- `gatehouse_openspec`: a reader of an approved task's owned test
  files and its `{removes_tests: PATH}` tag on the base, and
  `Gatehouse.OpenSpec.TaskCommit`
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex:33`)
  passing its change and task to the step.
- The orchestrator's train: the grant rule for its own commits.
