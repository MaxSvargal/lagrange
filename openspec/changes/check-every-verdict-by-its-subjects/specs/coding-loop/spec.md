## ADDED Requirements

### Requirement: `coding-loop/FR-2182` - a turn's listed subjects are each answered, and the runner checks the answers

A turn kind of `coding-loop/FR-2179` MAY declare `subjects/2`, returning a list of subjects. Each subject SHALL have:
- an `id` unique within the turn;
- a `class`;
- a `text`;
- `answers`: the answers its class allows;
- `blocking`: the answers that block;
- `evidence`: the answers that need a `path:line`;
- `reason`: the answers that need a reason.

When a kind declares subjects, the runner SHALL list each subject's id, text and allowed answers in the prompt, and SHALL add to the kind's schema an `answers` array of objects with `subject`, `answer`, `evidence` and `reason`. Before the kind's own `check/2`, the runner SHALL record one blocking finding, naming the subject, for each of these:
- a listed subject with no answer;
- a subject with more than one answer;
- an answer outside the subject's `answers`;
- an answer in `blocking`;
- an answer in `evidence` whose `path:line` does not exist in the turn's worktree;
- an answer in `reason` with an empty reason.

An answer naming no listed subject SHALL be recorded in an `extra_answer` event and otherwise ignored. A verdict of `pass` with any such finding SHALL be handled as `block`. The step that follows a blocking finding SHALL be the kind's `next/2` for a block. The turn's event SHALL hold the subjects and the answers.

#### Scenario: an unanswered subject blocks a pass {#coding-loop/FR-2182/S1}
- **GIVEN** a kind that lists subjects `a1` and `a2`, and a verdict `pass` that answers only `a1`, `met`, with an existing `path:line`
- **WHEN** the runner checks the answers
- **THEN** it records one blocking finding naming `a2` as unanswered and handles the verdict as `block`

#### Scenario: evidence that does not exist blocks {#coding-loop/FR-2182/S2}
- **GIVEN** a subject whose `met` needs evidence, answered `met` with `test/foo_test.exs:999` in a worktree where that file has 40 lines
- **WHEN** the runner checks the answers
- **THEN** it records a blocking finding naming the subject and `test/foo_test.exs:999`

#### Scenario: a departed answer blocks and an extra answer does not {#coding-loop/FR-2182/S3}
- **GIVEN** a subject of class `decision` with blocking answer `departed`, answered `departed`, and one more answer naming subject `zz`, which is not listed
- **WHEN** the runner checks the answers
- **THEN** it records one blocking finding for the decision and an `extra_answer` event naming `zz`, and no finding for `zz`

#### Scenario: an answer outside the set blocks {#coding-loop/FR-2182/S4}
- **GIVEN** a subject of class `access` allowing `met`, `missing` and `n/a`, answered `ok`
- **WHEN** the runner checks the answers
- **THEN** it records a blocking finding naming the subject and `ok`

### Requirement: `coding-loop/FR-2183` - the access checklist of a review is a list of subjects

The loop review SHALL list the access subjects of `coding-loop/FR-1630` as subjects of class `access`, with answers `met`, `missing` and `n/a`, where `missing` blocks, `met` needs evidence and `n/a` needs a reason. A cited SCR whose status is not `accepted` SHALL be a blocking finding without asking, as `FR-1630` sets. The review's schema SHALL hold no subject field other than the `answers` of `coding-loop/FR-2182`, and the `reviewed` event SHALL keep the answers under `checklist`, as `FR-1630` records them. A later class that a review, triage or brief turn lists SHALL be declared as a subject class of `coding-loop/FR-2182`, with no schema field of its own.

#### Scenario: a missing access answer blocks through the shared check {#coding-loop/FR-2183/S1}
- **GIVEN** a diff that adds `belongs_to :work_schedule` to a tenant resource, and a `pass` verdict answering that subject `missing`
- **WHEN** the runner handles the verdict
- **THEN** one blocking finding names the relation, the change goes to a repair run, and the `reviewed` event's `checklist` holds the answer

#### Scenario: the review schema has one subject field {#coding-loop/FR-2183/S2}
- **GIVEN** the review kind's schema after the access subjects are listed
- **WHEN** its properties are read
- **THEN** `answers` is the only property that holds per-subject answers, and no `checklist` property is in the schema
