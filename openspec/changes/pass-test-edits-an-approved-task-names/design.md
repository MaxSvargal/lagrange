## Context

`TestIntegrity` judges the diff against the base and blocks an agent's
finding (`packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex:82`
sets `report?` only for a non-agent actor). It has two finding kinds:
assertion lines lost (`weakened/2`, line 174) and an existing test
changed with no implementation file (`rewritten/4`, line 190). A test
file whose last lane commit is a person's is measured from that commit
(`verification/FR-1302`, `Gatehouse.Base.person_commit/3` at
`packages/gatehouse/lib/gatehouse/base.ex:423`). Lane and loop task
commits carry `Change:` and `Task:` trailers
(`Gatehouse.OpenSpec.TaskCommit`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex:33`),
and `mix gatehouse.openspec.task_commit` runs the step as an agent
before it commits
(`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.task_commit.ex:56`).
The plugin's PreToolUse guard runs `readonly` and `test_integrity` as an
agent before a plain `git commit`, with no message to read
(`packages/gatehouse_openspec/priv/claude_plugin/scripts/precommit.sh:81`).

The approved, unbuilt `accept-the-test-edits-a-change-declares`
(`verification/FR-1389`, `FR-1390`) reads the change of the `Change:`
trailer on the base and reports a finding on a file the change declares;
`let-an-agent-rewrite-a-test-under-review` (`verification/FR-1044`) adds
the self-declared `Test-Rewrite:` trailer and a review item. This change
is built on both.

The train is the orchestrator's queue (`trainq.sh` in the orchestrator's
own directory, outside the repository). Its `hotfix` verb lands a branch
with no gate under an owner grant of 2026-11-27 (translated: the
orchestrator may skip any check to apply a hotfix). Lanes that
`test_integrity` refuses hand a patch to a person, who commits it with
`Approved-By: person`, `Approval-Rule: by-name` and `Person:` trailers.

## Evidence

- 2026-11-28, RESHER lane rs235 (change 235, tasks 1.2 and 2.1): the
  approved decision 2.1 drops `s3_copy_encryption_tests` from
  `s3_test.exs` (Garage ignores the SSE header). `test_integrity` refused
  the lane commit for the test removal; a person committed the patch by
  hand (patch `rs235-1128.patch`, message `rs235p-1128.msg` in the
  orchestrator's directory: "Person commit: test_integrity asks a person
  for the test removal").
- 2026-11-28, RESHER lane rsredfix: lowering the Cyrillic baseline of
  `user_self_edit_committed_test` from 59 to 58 after a test edit that
  came without a `lib/` change was refused; a person committed it
  (`rsredfixp-1128.msg`: "test_integrity asks a person for test edits
  that come without lib/ changes").
- 2026-11-29, Lagrange lane lgrehfix (report `lgrehfix-1129.md` in the
  orchestrator's directory): two test defects in
  `packages/lagrange_loop/test/lagrange/loop/slot_share_test.exs`, fixed
  with every assertion of `coding-loop/FR-525/S1` and `S2` kept. The gate
  reported "test_integrity on slot_share_test.exs (test changed without
  lib change; a person may need to commit it)".
- In all three the edit was what an approved task or decision asked for,
  and a person commit by hand was the only way through. Nothing in the
  refusal named a way an agent could take.

## Goals / Non-Goals

**Goals:** a lane commit doing what its approved task says passes with
no person; a removal or weakening passes only when an approved task
names it; the refusal tells the coder the trailer that would pass; the
train makes a person-shaped commit only under a grant.

**Non-Goals:** implementation; changing FR-1044's review; a commit with
no change to read (judged as `verification/FR-1002`).

## Decisions

- **D1. Ownership is the task's, read on the base.** A test file is
  owned by task T of approved change C when, in C as the base holds it,
  T's text names the path or a glob that matches it, or T names a
  scenario id whose `test:` in C's `contract.yaml` or
  `proposed/contract.yaml` is the file, or C's `.openspec.yaml` lists a
  matching glob under `test_edits:` (FR-1389's key, change-wide). A draft
  or archived change owns nothing. This answers FR-1389's open question
  (the `Task:` trailer picks the task). *Alternative:* the change's union
  of declarations, as FR-1389 reads with no `Task:`. Rejected for
  removals: a task about one file would excuse another task's file.
- **D2. Every commit that touched the file names the owner.** The
  finding on file F passes only when every lane commit between the
  measuring origin (the base, or F's last person commit) and HEAD that
  touched F carries `Change: C` and `Task: T` of a task that owns F. One
  untrailered commit in the chain leaves F judged as FR-1002 says, so a
  covered commit cannot launder an uncovered one.
- **D3. Read where the message exists.** The decision runs in
  `task_commit` (it knows C and T before it commits and passes them to
  the step), in the `commit-msg` hook (the trailers of the message), and
  in the gate over the lane's commits. The PreToolUse guard has no
  message: for a finding on a file some approved task on the base owns,
  it reports and leaves the block to the `commit-msg` hook, which reads
  the message; for any other finding it blocks as today. Both hooks and
  the gate apply the same rule, so no single place lets a removal
  through.
- **D4. A removal needs its own words.** A weakening finding (assertion
  lines lost) or a deleted test file passes only when T carries a
  `{removes_tests: PATH}` tag (several allowed, a path or a glob) or a
  sentence of T's text that names the path with one of the verbs remove,
  drop or delete. A rewrite finding with no assertion lost needs only D1.
  A weakening that passes opens FR-1044's review item, closed by the
  reviewer session, the orchestrator or a person, never the coder.
  *Alternative:* any owned file may lose assertions (FR-1389 as written).
  Rejected: "shorten the setup of x" would excuse deleting x's failing
  test.
- **D5. The refusal is a recipe.** Each blocking finding names the file,
  up to three approved tasks on the base that own it (`C task T`), the
  trailers `Change: C` and `Task: T` or the command
  `mix gatehouse.openspec.task_commit C T` that would pass it, for a
  weakening the `{removes_tests: F}` tag an SCR to C would add, and, last,
  a person commit. With no owning task it says so and names the SCR.
- **D6. Grants, never forged trailers.** A grant is an entry under
  `source_rules: [integrity: [grants: [...]]]` in `.gatehouse.exs`, the
  person's file (`let-an-agent-rewrite-a-test-under-review` D6): `id`,
  `repo`, path `globs`, `kind` (`rewrite` or `removal`), `expires`
  (a date) and `by` (the person). A commit with `Grant: ID` passes a
  finding the entry covers, for an actor other than `agent`, before the
  expiry; the step names the grant. A `Grant:` trailer on an agent's
  commit is a blocking finding. The train makes the commit itself only
  under such a grant, with `Grant: ID` and no `Approved-By: person` or
  `Person:` trailer; with none it hands the patch to a person as today.
  The owner's hotfix grant of 2026-11-27 is a landing grant, not one of
  these; the train does not read it as a test grant.

## Risks / Trade-offs

- [A coder names an unrelated approved task that owns the file] -> the
  task owns that file in approved text; a removal still needs D4's
  words; the weakening opens a review item.
- [A removal-verb sentence matches by accident] -> it is approved text
  naming that very path; the review item of FR-1044 still opens.
- [A wide grant glob] -> each grant has an expiry and a named person; the
  step names the grant on every use.
- [The PreToolUse guard lets an owned finding pass to the commit-msg
  hook] -> the hook and the gate both judge it; `--no-verify` is
  forbidden to lanes and the gate over commits still refuses.
- [FR-1389 as approved says a declared finding never blocks] -> this
  change narrows it for weakening; see Open Questions.

## Migration Plan

No data. `.gatehouse.exs` gains `grants: []` only when a person adds one.
Rollback: revert; findings are judged by FR-1389 and FR-1002 again.

## Open Questions

- FR-1389 (approved, unbuilt) reports a finding on any declared file,
  weakening included; D4 blocks a weakening the task does not name.
  Options: (a) an SCR to `accept-the-test-edits-a-change-declares` that
  limits FR-1389 to rewrite findings and points weakening to this
  change's FR-1597; (b) build FR-1389 as written and let FR-1597 add a second
  check; (c) drop D4. Recommended: (a), written by the orchestrator when
  this draft is approved, before either is built.
- Should a grant's `kind: removal` require a task as well? Recommended:
  no; a grant is the person's own decision and names its globs.

## Reuse record

- `Gatehouse.SourceRules.TestIntegrity`, `Gatehouse.Base` trailers and
  `person_commit/3`, `Gatehouse.OpenSpec.TaskCommit`, the declaration
  reader of FR-1389, the review item of FR-1044, `.gatehouse.exs`
  `source_rules: [integrity:]`.

## Forward review

### Related changes

- `accept-the-test-edits-a-change-declares`: required, narrowed (Open
  Questions).
- `let-an-agent-rewrite-a-test-under-review`: required (review item).
- `tell-the-coder-what-is-not-a-blocker`: its text for this finding
  follows D5.

### Options

Two-way door: one tag, one trailer, one config key.

### Load and time budget

One `git log` of the lane's trailers and one read of the named change on
the base per step run.

### Complexity

O(test files in the diff x lane commits touching them).

### Resource bounds

None new.

### Recursion and re-entry

n/a.

### Failure and degraded mode

No readable change or task on the base: judged as `verification/FR-1002`.

### Security and tenancy

Ownership, removal tags and grants are read from the base only; an agent
cannot write any of them for the commit under check, and a `Grant:`
trailer from an agent blocks.

### Public interface

Task tag `{removes_tests: PATH}`, trailer `Grant:`, key `integrity:
[grants:]`, the refusal words. Compatible.

### Observability

The step names, per finding, the owning task or grant that passed it.

### Second and third step

A product's own gate preset reads the same tag and grants (RESHER cases
of the Evidence).

### Grounding

`packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex:82`,
`packages/gatehouse/lib/gatehouse/base.ex:423`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex:33`.
