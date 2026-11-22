## ADDED Requirements

### Requirement: `coding-loop/FR-777` - the coder's prompt names the kinds of blocker and what is never one

The coder's system prompt SHALL NOT hold the sentence "set `blocked` to
that blocker". In its opening paragraph it SHALL tell the coder, when the
task cannot be done in the checkout, to change nothing and set `blocked`
to an object with its `kind`, the task or change it waits `on`, and its
`evidence`, the command and its output line or the file and line read; it
SHALL name the four kinds `waits_on_task`, `waits_on_change`,
`needs_person` and `missing_machine`; it SHALL say that the runner waits
by itself on the first two and asks a person only for the last two; and it
SHALL say that a gate queued behind another run, a test result the coder
has not seen, and an edit to a test file the change's tasks or contract
declare are never blockers, naming `mix gatehouse.heavy wait ID` and the
runner's gate for the first. The prompt SHALL keep the three tagged blocks
of `coding-loop/FR-483` unchanged and SHALL NOT name `mix precommit`, `mix
prepush` or `mix gatehouse.run` outside a `Bad:` line. The loop branch of
`lagrange-lane-protocol` SHALL state the same rules.

#### Scenario: the pinned blocker text {#coding-loop/FR-777/S1}
- **WHEN** the loop renders the coder's system prompt
- **THEN** it holds "set `blocked` to an object with its `kind`", each of the four kind names, "The runner waits by itself on `waits_on_task` and `waits_on_change` and asks a person only for `needs_person` and `missing_machine`", "These are never blockers: a gate queued behind another run" and "an edit to a test file that this change's tasks or contract declare", and does not hold "set `blocked` to that blocker"

#### Scenario: the earlier guards still hold {#coding-loop/FR-777/S2}
- **WHEN** the rendered system prompt is split into its tagged blocks and its lines outside `Bad:` lines are read
- **THEN** there are exactly the three blocks of `coding-loop/FR-483`, "the runner's check after the turn is the task's proof" is present, and `mix precommit`, `mix prepush` and `mix gatehouse.run` are absent

### Requirement: `coding-loop/FR-778` - the closing note's `blocked` is a structured field

The closing note's schema SHALL give `blocked` as an object with `kind`,
one of `waits_on_task`, `waits_on_change`, `needs_person` and
`missing_machine`; `on`, the task id or change name waited on; `evidence`;
and `text`; `kind` and `evidence` required. The runner SHALL accept a
string `blocked` as kind `unclassified` with that text and SHALL park it
as it parks a blocked note today.

#### Scenario: the schema's shape {#coding-loop/FR-778/S1}
- **WHEN** the closing note's schema is read
- **THEN** `blocked` is an object whose `kind` enumerates exactly the four kinds and whose required keys are `kind` and `evidence`

#### Scenario: a string from an older session {#coding-loop/FR-778/S2}
- **GIVEN** a recorded turn whose closing note sets `blocked` to the string "waits for change x to land"
- **WHEN** the runner judges the turn
- **THEN** the run parks with the ask `blocked: task 1.1: waits for change x to land` and the `verdict` event's `blocked_kind` is `unclassified`

### Requirement: `coding-loop/FR-779` - the runner waits on a wait and asks only for a person or a machine

A blocked note of kind `waits_on_task` SHALL place the hold `after:ON` of
`coding-loop/FR-766`; one of kind `waits_on_change` SHALL place the hold
`change:ON`, which SHALL lift when the named change's archive commit or
its landed branch is on the base. Neither SHALL open an ask or an inbox
item. A note of kind `needs_person` or `missing_machine` SHALL park the
run with the ask `blocked: task ID: KIND: TEXT (evidence: EVIDENCE)`. The
`verdict` event of every blocked note SHALL carry `blocked_kind`, and each
day row of `metrics --days N --json` SHALL carry `blocked`, the count of
blocked notes per kind.

#### Scenario: a wait on an earlier task is a hold {#coding-loop/FR-779/S1}
- **GIVEN** task 2.1 whose note sets `blocked` to kind `waits_on_task`, on `1.1`, evidence "git -C W log --oneline: no commit of task 1.1"
- **WHEN** the runner judges the turn
- **THEN** no ask and no inbox item open, and `status` lists `after:1.1` for 2.1

#### Scenario: a wait on another change lifts by itself {#coding-loop/FR-779/S2}
- **GIVEN** a note of kind `waits_on_change` on change `x`, with evidence
- **WHEN** the runner judges the turn, and later the archive commit of `x` reaches the base
- **THEN** `status` lists `change:x` with no ask, and once the commit is on the base the task runs with no answer

#### Scenario: a person item carries its kind and evidence {#coding-loop/FR-779/S3}
- **GIVEN** a note of kind `needs_person`, text "sign in to the provider console", evidence "provider login: 401"
- **WHEN** the runner judges the turn
- **THEN** the run parks with the ask `blocked: task 2.1: needs_person: sign in to the provider console (evidence: provider login: 401)`

#### Scenario: blocked notes are counted by kind {#coding-loop/FR-779/S4}
- **GIVEN** on one day two `waits_on_task` notes, one `needs_person` note and one string note
- **WHEN** `metrics --days 1 --json` runs
- **THEN** the day's `blocked` reads `waits_on_task` 2, `needs_person` 1, `unclassified` 1

### Requirement: `coding-loop/FR-780` - a blocked note that is not a blocker goes back to the coder once

Before routing a blocked note the runner SHALL check it, first match
wins: with no `evidence` it SHALL resume the session with the line "a
blocked note names its evidence"; with `evidence` that names a queued gate
it SHALL neither resume nor park, and SHALL judge the turn as finished and
run its gate on the tree; with kind `needs_person` and `evidence` naming
`test_integrity` and a test file the change's tasks or contract name, it
SHALL resume the session with a line naming `verification/FR-1389`; with
kind `waits_on_task` whose task's commit is on the branch, it SHALL resume
the session naming that commit. A run SHALL be resumed at most once this
way; the same note again SHALL park as an ask that quotes the rule.

#### Scenario: no evidence, one resume {#coding-loop/FR-780/S1}
- **GIVEN** a note of kind `missing_machine` with empty `evidence`, then the same note from the resumed session
- **WHEN** the runner judges each turn
- **THEN** the first resumes the session with "a blocked note names its evidence", and the second parks with an ask that quotes that rule

#### Scenario: a queued gate is not a blocker {#coding-loop/FR-780/S2}
- **GIVEN** a note of kind `needs_person`, evidence "Gate not run: queued behind a heavy run"
- **WHEN** the runner judges the turn
- **THEN** no ask opens, no resume is sent, and the runner's gate runs on the turn's tree

#### Scenario: a declared test edit is not a person item {#coding-loop/FR-780/S3}
- **GIVEN** a change whose task 1.2 names `test/a_test.exs`, and a note of kind `needs_person`, evidence "test_integrity: test/a_test.exs changed, no implementation file"
- **WHEN** the runner judges the turn
- **THEN** no ask opens and the session is resumed with a line naming `verification/FR-1389`

#### Scenario: the awaited task is already here {#coding-loop/FR-780/S4}
- **GIVEN** a note of kind `waits_on_task` on `1.1`, and the run's branch holding task 1.1's commit `abc1234`
- **WHEN** the runner judges the turn
- **THEN** no hold is placed and the session is resumed with "task 1.1 is on this branch at abc1234"
