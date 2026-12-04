# SCR-002: a subject derived from the task text is refused or useless in a product whose tasks are not English

Status: accepted

Recommended: accept; with no `--subject`, marker or note subject, the subject is the change's title and the task id, never the task text; this supersedes SCR-001's clause cut and its one-word refusal.

<!-- Written by the agent drafting name-a-task-commit-by-its-change-and-task, folded here because no FR-237 task of this change is ticked. -->

## Trigger

Signature: repeat-gap
Criterion: `coding-loop/FR-237`
Iterations affected: every task commit of a RESHER lane (tasks in Russian,
`.gatehouse.exs` `cyrillic: :forbid`), and e12af8bd1, a23d8b4d7 named in
SCR-001
Cost to date on this criterion: $0.00

## Current text

> TEXT being, in this order, the `--subject` option of `mix
> gatehouse.openspec.task_commit`, the task's `{subject: TEXT}` marker, the
> `subject` field of the loop's closing note, or a subject derived from the
> first sentence of the task's first line: the sentence whole when it is at
> most 50 characters; else its longest leading run of clauses [...] When no
> source gives a subject of at least two words, `mix
> gatehouse.openspec.task_commit` SHALL exit non-zero naming `--subject` and
> `{subject:}` and commit nothing

(SCR-001's accepted replacement.)

## Why the loop cannot satisfy it

A task's text is a test plan, not a commit subject. In Lagrange the cut
gives `Write` and ``Run `mix precommit` `` (SCR-001); the clause cut and
the refusal fix the form but still stop a lane on every task that opens
with a long code span. In a product whose tasks are in Russian every
derived subject is refused by the product's commit-msg hook, so every task
needs a person or the coder to write a subject: SCR-001 turns that into a
refusal, not a commit. The change name and the task id are English, short,
and always a subject the hook accepts.

## Fault layer

Spec

The requirement fixes the fallback to a derivation from the task text;
no derivation from text in another language passes a hook that forbids it.

## Proposed replacement

> The subject of a task commit, written for the loop and for a lane by
> `Gatehouse.OpenSpec.TaskCommit.message/3`, SHALL be TEXT alone, with no
> other prefix (the `Change:` and `Task:` trailers carry the change and
> the task), TEXT being, in this order, the first sentence of the
> `--subject` option of `mix gatehouse.openspec.task_commit`, of the task's
> `{subject: TEXT}` marker or of the `subject` field of the loop's closing
> note, cut at a word boundary to at most 50 characters, or else the
> change's title followed by the task id. The change's title SHALL be the
> change name without a leading run of digits and its hyphen, hyphens read
> as spaces and the first letter capitalised, cut at a whole word so that
> the subject is at most 50 characters, with trailing dangling words
> removed. A commit of several tasks SHALL take the title followed by
> `<first id> to <last id>`. The subject SHALL never be derived from the
> task's text. When the repository's commit-msg hook refuses the commit,
> `mix gatehouse.openspec.task_commit` SHALL exit non-zero with the hook's
> reason and SHALL name `--subject` and the `{subject:}` marker as the ways
> to give another subject, and nothing SHALL be committed.

Scenarios (S1 keeps its title over a given subject; S2, S3, S7 to S9 are
rewritten; S4 to S6 are unchanged; S10 to S12 are new):

> #### Scenario: the sentence is cut at a word {#coding-loop/FR-237/S1}
> - **GIVEN** a task given the subject "Prove the test kit under rootless, after 3.5. As each account starts it runs more" by `--subject`
> - **WHEN** its commit message is built
> - **THEN** the subject is `Prove the test kit under rootless, after 3.5`, and a longer given sentence ends at the last whole word within 50 characters

> #### Scenario: the loop writes it {#coding-loop/FR-237/S2}
> - **GIVEN** a loop run of a task with a long text and a closing note with no `subject`
> - **WHEN** the task commits
> - **THEN** the commit subject is the change's title and the task id, the same subject a lane's `mix gatehouse.openspec.task_commit` writes for that task

> #### Scenario: every open change name fits the hook {#coding-loop/FR-237/S3}
> - **GIVEN** every change name under `openspec/changes` including the longest, and task ids `1.1` and `12.10`
> - **WHEN** `TaskCommit.message/3` builds each message with no subject given
> - **THEN** every subject is 50 characters or fewer, ends in the task id, and the repository's commit-msg hook accepts it

> #### Scenario: a refused subject names the ways out {#coding-loop/FR-237/S7}
> - **GIVEN** the repository of S4 and task 2.1 with no marker
> - **WHEN** `mix gatehouse.openspec.task_commit c 2.1 --subject` runs with a subject holding a character outside ASCII
> - **THEN** it exits non-zero naming the hook's reason, `--subject` and `{subject:}`, and HEAD is unchanged

> #### Scenario: a numbered change name loses its number {#coding-loop/FR-237/S8}
> - **GIVEN** change `08-add-notifications-and-integration-framework` and its task 5.3
> - **WHEN** its commit message is built with no subject given
> - **THEN** the subject is `Add notifications and integration framework 5.3`

> #### Scenario: a long change name is cut at a whole word {#coding-loop/FR-237/S9}
> - **GIVEN** change `fix-three-product-lane-tooling-defects-found-on-1115` and its task 3.6
> - **WHEN** its commit message is built with no subject given
> - **THEN** the subject is `Fix three product lane tooling defects found 3.6`, 50 characters or fewer, with no dangling `on`

> #### Scenario: a task in another language commits with no subject given {#coding-loop/FR-237/S10}
> - **GIVEN** the repository of S4, change `add-stock-check` and its staged task 2.1 whose text is in Russian, with no marker
> - **WHEN** `mix gatehouse.openspec.task_commit add-stock-check 2.1` runs
> - **THEN** the commit is made with the subject `Add stock check 2.1`, and the hook accepted it

> #### Scenario: several tasks name the first and the last {#coding-loop/FR-237/S11}
> - **GIVEN** change `pace-calls-per-connection` with tasks 1.1, 1.2 and 2.1 newly ticked and staged
> - **WHEN** `TaskCommit.commit_ticked/4` commits them with no subject given
> - **THEN** the subject is `Pace calls per connection 1.1 to 2.1`, and a `Task:` trailer names each task

> #### Scenario: no subject given, the change title and task id {#coding-loop/FR-237/S12}
> - **GIVEN** change `deliver-outbound-messages-with-receipts` and its task 2.1 "Write `platform/FR-297/S1` to `S3` first in `test/delivery_retry_test.exs`; then add the backoff"
> - **WHEN** its commit message is built with no option, marker or note
> - **THEN** the subject is `Deliver outbound messages with receipts 2.1`

## Behavior change?

**YES**

With no subject given, a commit that SCR-001 would subject with the task's
clauses, or refuse, is made with the change's title and the task id. A
given subject (`--subject`, marker, note) is unchanged. Under the accepted
SCR-001 a lane stops; under this one it commits.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] specs/coding-loop/spec.md: the replacement above, superseding
  SCR-001's text, S8 and S9
- [x] contract.yaml (a person step: `person/001-contract.yaml.patch` adds S10 to S12): `coding-loop/FR-237/S1`, `S3`, `S7` to `S12` in
  `test/task_commit_test.exs` (`gatehouse_openspec`); `S2` and `S6` in
  `test/lagrange/loop/progress_test.exs` (`lagrange_loop`)
- [x] tasks.md: task 1.1 writes S1, S3 and S7 to S12 first and replaces the
  task-text derivation and the several-task `N tasks:` message with the
  title (oracle: a cut that counts the title alone to 50 makes S9 52
  characters; a title that keeps the leading number gives `08 add ...` in
  S8); task 1.2 makes `Lagrange.Loop.Prompt` describe the note's `subject`
  as an optional English summary, no longer asked for when the task text
  is not ASCII (oracle: a runner that passes the task's first sentence as
  the subject commits S2 with the task text)
- [x] design.md: D1 and D2 take the title fallback; the clause cut goes
- [x] SCR-001: `Status: superseded`, `Superseded-by:` this file
- [x] tests for `coding-loop/FR-237/S1` to `S3`, `S7` to `S12` (S11 waits on make-the-commit-the-gate SCR-001)

## Alternatives considered

- B: keep the task-text derivation when its cut passes the product's
  text rule and holds two words, else the title. Rejected: two rules to
  predict, the hook's text rule mirrored inside `gatehouse_openspec`, and
  Lagrange subjects such as ``Run `mix precommit` `` that say less than
  the title.
- Keep SCR-001 and have coders write subjects. Rejected: a stopped lane
  per Russian task.
- A separate change after this one (the draft
  `name-a-task-commit-by-its-change-and-task`). Rejected: this change's
  FR-237 tasks are not started, so building the clause cut first would be
  thrown away.

## Decision

By: person (owner, standing permission 13)
Date: 2026-11-19
Rationale: accepted as recommended (option A); a derived subject is the change title and task id, which every product hook accepts; supersedes SCR-001's clause cut and one-word refusal. No FR-237 task is ticked, so nothing built is undone.
