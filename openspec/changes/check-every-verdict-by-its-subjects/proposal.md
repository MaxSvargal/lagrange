## Why

The reviewer answers with one verdict schema (`packages/lagrange_loop/lib/lagrange/loop/turn/review.ex:28-61`): `verdict`, free `findings` and `summary`. A model can answer `pass` without saying anything about a point the runner cared about, and nothing notices. Four approved requirements each fix this for themselves with a list the runner computes and the model must answer item by item:

- `coding-loop/FR-1630` (`check-access-in-every-review-and-task-record`): a `checklist` of access subjects answered `met`, `missing` or `n/a`.
- `coding-loop/FR-2178` (`check-design-decisions-and-nil-tenants-in-review`): design decisions answered `met`, `scr` or `departed`, and tenant fields answered `met` or `missing`.
- `coding-loop/FR-2175` (`check-a-task-is-ready-before-its-turn`): the triage turn answers `ready` or `blocked`, naming a `path:line` against each cited rule.
- `coding-loop/FR-2164` (`brief-thin-tasks-for-sonnet`): the brief turn names the files, functions and scenario ids of a thin task.

Each one adds its own schema field, its own "a missing answer blocks" rule and its own evidence check. Written four times, they will drift: one checks that a cited line exists, another does not, and a third forgets the unanswered subject.

## What Changes

- **`coding-loop/FR-2182`: one subjects/answers schema, checked by the runner.** A turn kind of `declare-each-turn-kind-once` may declare `subjects/2`. Each subject has an id, a class, a text, the answers its class allows, which of them block, and whether an answer needs evidence. The runner puts the subjects in the prompt and adds `answers: [{subject, answer, evidence, reason}]` to the kind's schema. One shared check turns three cases into blocking findings: a listed subject with no answer, an answer outside the class's set, and a blocking answer. Evidence that names a `path:line` missing from the worktree also blocks, and an answer to an unlisted subject is recorded and ignored. A `pass` with any such finding is handled as `block`. What a blocking finding does next is the kind's `next/2`: the review sends the change back, and triage parks the task.
- **`coding-loop/FR-2183`: the review uses it for the access checklist.** The `checklist` field of `coding-loop/FR-1630` becomes subjects of class `access` with answers `met` (evidence required), `missing` (blocking) and `n/a` (reason required). The `reviewed` event keeps the answers under `checklist`. The approved changes behind `FR-2178`, `FR-2175` and `FR-2164` gain this change in `depends_on`, and declare their subjects as classes (`decision`, `tenant_field`, `premise`, `brief`) with no schema of their own.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2182`, `coding-loop/FR-2183` (added).

## Non-Goals

- Changing what any checklist asks. The subjects, answers and blocking rules of `FR-1630`, `FR-2178`, `FR-2175` and `FR-2164` stay as approved. Only their encoding is shared.
- Scoring answers or judging their quality by another model. The check is deterministic: presence, allowed value and whether the evidence exists.
- The `lagrange-reviewer` skill's lane review. It reads the same items from its SKILL.md, and the runner check covers loop reviews only.

## Metric

- `unanswered_subjects_passed`: reviews that ended `pass` while a listed subject had no answer or a blocking one. Baseline: not measurable today, because the review schema has no subjects. Target: 0 from landing, and every subject-listing kind uses `FR-2182` with no schema field of its own. Guard: review send-backs per change rise by at most one per ten changes against the two weeks before landing. Details in design.md, Observability.

## Impact

- New `packages/lagrange_loop/lib/lagrange/loop/turn/subjects.ex`. `packages/lagrange_loop/lib/lagrange/loop/turn.ex` gains the optional `subjects/2` callback. The `review` kind module (from `packages/lagrange_loop/lib/lagrange/loop/reviewer.ex`) and its access subject listing from `FR-1630` change.
- Approved changes that gain this change in `depends_on`: `check-design-decisions-and-nil-tenants-in-review`, `check-a-task-is-ready-before-its-turn`, `brief-thin-tasks-for-sonnet`.
- Products: none.
