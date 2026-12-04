# SCR-001: coding-loop/FR-237 lets the word cut leave a one-word or comma-ended subject

Status: superseded

Recommended: accept; derive the subject from whole clauses, drop trailing punctuation by character, and refuse a lane commit whose cut keeps fewer than two words, naming `--subject` and `{subject:}`.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: repeat-gap
Criterion: `coding-loop/FR-237`
Iterations affected: 6 commits since 2026-11-14 (e12af8bd1, a23d8b4d7, e36cf1699, 9f91d41db, 4f10d063a, 3baa433bf)
Cost to date on this criterion: $0.00

## Current text

> TEXT being, in this order, the `--subject` option of `mix
> gatehouse.openspec.task_commit`, the task's `{subject: TEXT}` marker, the
> `subject` field of the loop's closing note, or the first sentence of the
> task's first line, cut at a word boundary to at most 50 characters, so the
> subject is within the 72 characters the commit-msg hook allows for any
> change name

## Why the loop cannot satisfy it

The text is met as written and still gives subjects no reader can use.

- e12af8bd1 has the subject `Write`. Its task, 3.6 of
  let-a-product-lane-use-its-own-kit-checkout, starts "Write
  `Mix.Tasks.Gatehouse.Install/names-the-elixir-plugin-hook` first in ...":
  the backticked span is one word of 56 characters, so the last whole word
  within 50 characters is the first.
- a23d8b4d7, e36cf1699, 9f91d41db, 4f10d063a and 3baa433bf have the subject
  ``Run `mix precommit`,``. The task text is "Run `mix precommit`, `MIX_ENV=test
  mix gatehouse.openspec.ids`, ...". The cut keeps the comma because
  `Gatehouse.OpenSpec.TaskCommit` trims with `String.trim_trailing(text,
  ",;: ")`, which removes that exact suffix, not those characters.
- In a product whose tasks are in Russian the cut is Russian, and a
  commit-msg hook that refuses Cyrillic refuses it. The `--subject` option,
  the marker and the note (S4 to S7 of this change) give the way out; this
  SCR does not change them.

A cut "at a word boundary" cannot tell a clause from a fragment, so a code
fix inside the current text still leaves `Write`.

## Fault layer

Spec

The requirement fixes the derivation to a word cut, and the trim defect
is in the code that implements that sentence. A code fix of the trim alone
leaves the one-word subject, which the text allows.

## Proposed replacement

> TEXT being, in this order, the `--subject` option of `mix
> gatehouse.openspec.task_commit`, the task's `{subject: TEXT}` marker, the
> `subject` field of the loop's closing note, or a subject derived from the
> first sentence of the task's first line: the sentence whole when it is at
> most 50 characters; else its longest leading run of clauses, a clause
> ending before `,`, `;` or `:`, that is at most 50 characters and holds at
> least two words; else its longest leading run of whole words within 50
> characters that holds at least two words, with trailing dangling words
> and trailing `,`, `;` and `:` characters removed; so the subject is within
> the 72 characters the commit-msg hook allows for any change name. When no
> source gives a subject of at least two words, `mix
> gatehouse.openspec.task_commit` SHALL exit non-zero naming `--subject` and
> `{subject:}` and commit nothing, and the loop SHALL ask the coder's
> closing note for a subject and, with none, take the longest whole-word
> run within 50 characters.

New scenarios beside S1 to S7:

> #### Scenario: a sentence is cut at a clause {#coding-loop/FR-237/S8}
> - **GIVEN** a task "Run `mix precommit`, `MIX_ENV=test mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Verify each exits 0."
> - **WHEN** its commit message is built
> - **THEN** the subject is ``Run `mix precommit` `` with no trailing comma

> #### Scenario: a one-word cut is refused in a lane {#coding-loop/FR-237/S9}
> - **GIVEN** a staged task 3.6 "Write `Mix.Tasks.Gatehouse.Install/names-the-elixir-plugin-hook` first in `test/install_test.exs`" with no marker
> - **WHEN** `mix gatehouse.openspec.task_commit c 3.6` runs
> - **THEN** it exits non-zero naming `--subject` and `{subject:}`, and HEAD is unchanged

## Behavior change?

**YES**

A subject that the word cut gives today as one word, or ending in `,`,
`;` or `:`, changes or is refused. A lane that hits S9 must pass
`--subject`. Subjects of at most 50 characters, and every source above the
derivation, are unchanged.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml: add `coding-loop/FR-237/S8` and `S9`, each with
  `test: test/task_commit_test.exs` and `app: gatehouse_openspec`
- [ ] specs/coding-loop/spec.md: the replacement above and S8, S9
- [ ] tasks.md: task 1.1 also writes S8 and S9 first and replaces the trim
  with a character trim; design D2 asks for the note's subject also when
  the derivation keeps fewer than two words
- [ ] tests for `coding-loop/FR-237/S8`, `coding-loop/FR-237/S9`

## Alternatives considered

- Fix only the trim (code). Rejected: it removes the comma and leaves
  `Write`, which the current text allows.
- Drop backticked spans from the derivation so prose words fit. Rejected:
  ``Write first in`` is no better, and the spans name what the task
  touches.
- A minimum of three words. Rejected: ``Run `mix precommit` `` is a good
  subject of two words, a backticked span counting as one.

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: accept as recommended. The subject is cut at a whole clause with trailing punctuation removed, and a cut under two words refuses the commit naming --subject.
Superseded-by: scr/002-a-derived-subject-fails-a-product-hook.md (2026-11-19)
