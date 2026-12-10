## Context

The reviewer's schema (`packages/lagrange_loop/lib/lagrange/loop/turn/review.ex:28-61`) has `verdict`, `findings` and `summary`. `verdict/3` (`turn/review.ex:215-233`) trusts the model's `blocking` flag and its verdict. `check-access-in-every-review-and-task-record` adds a `checklist` field and a runner rule that a missing answer blocks (its design, "the schema gains `checklist`"). Three later changes add the same shape for design decisions and tenant fields (`FR-2178`), premises (`FR-2175`) and briefs (`FR-2164`). `declare-each-turn-kind-once` gives each kind a `schema/0` and a `check/2`, and this change gives those a shared subject part.

## Goals / Non-Goals

Goals: one encoding for "the runner asks, the model answers each item". One deterministic check. No per-feature schema field.

Non-goals: see proposal.md.

## Decisions

- **D1. The runner lists the subjects; the model never invents them.** The point of every checklist above is that the model cannot skip an item. If the model chose the subjects, it could leave one out. Subjects come from the diff, the task or the design, computed by code.
- **D2. A class carries the answer set and the blocking rule.** `access`, `decision`, `tenant_field`, `premise` and `brief` differ only in their answers and in which answers block. A class is a small map in the declaring kind's module, not a new module per class.
- **D3. Evidence is checked for existence only.** A `path:line` that does not exist in the worktree is a fabricated citation and blocks. Whether the cited test really refuses the actor is the reviewer's judgement, and the mutation run of `prove-cheap-tier-tests-catch-faults` tests it later. A deeper check here would need a model again.
- **D4. Blocking is data; what follows is the kind's.** The review sends a block back to repair, triage parks the task (`FR-2175`), and the brief discards its edit (`FR-2164`). The shared check returns findings, and `next/2` of `declare-each-turn-kind-once` decides the step. So triage needs no special runner path.
- **D5. Event shape stays.** `FR-1630` records the answers under `checklist` in the `reviewed` event, and the event keeps that name. Only the schema property is renamed to `answers`, which no event reader sees.
- **D6. Order: access first, then the shared schema.** `check-access-in-every-review-and-task-record` was asked for by the owner over shipped access escapes, and it has waited since 2026-11-28. Holding it back for this refactor would keep a security gap open longer. It lands with its own field, and task 2.1 here migrates it. `FR-2178`, `FR-2175` and `FR-2164` are not started, and gain this change in `depends_on`.

## Risks / Trade-offs

- [A model that answered `n/a` freely now has to give a reason] -> the rule is the same as `FR-1630`'s, and an empty reason is a finding the repair run fixes in one line.
- [More subjects make the prompt longer] -> one line per subject. `FR-1630` already measured its subject list as cheap ("a false subject costs one line").
- [A line number shifts between the model's read and the check] -> both read the same worktree at the same commit. The check runs right after the turn, with no edit in between, because review and triage are read-only.

## Forward review

### Related changes

- `declare-each-turn-kind-once`: depended on, for `schema/0`, `check/2` and `next/2`.
- `check-access-in-every-review-and-task-record`: depended on. Its checklist is migrated (D6).
- `check-design-decisions-and-nil-tenants-in-review`, `check-a-task-is-ready-before-its-turn`, `brief-thin-tasks-for-sonnet`: gain this change in `depends_on`, and declare their classes.
- `keep-one-model-table`: independent.

### Options

Two-way door: the schema is internal between the runner and its own agent sessions. No product reads it, and event names stay (D5).

### Load and time budget

One `File.stat` and one line count per evidence answer, under a millisecond each. A review lists tens of subjects.

### Complexity

O(subjects + answers) per turn.

### Resource bounds

No processes or files beyond reading cited files once.

### Recursion and re-entry

A blocked review goes to repair and then to a new review, which lists the subjects again from the new diff. The bound is the existing `repairs:` limit.

### Failure and degraded mode

A malformed `answers` array (not a list, or items without `subject`) gives every listed subject as unanswered, so the turn blocks. That is the safe side for a review. For triage it parks the task with the reason, which the orchestrator sees.

### Security and tenancy

This change strengthens the access and tenant-field checks: a fabricated citation now blocks (D3). Nothing loosens.

### Public interface

New: the optional `subjects/2` callback and the `answers` schema property. Unchanged: `reviewed` event fields, `checklist` included.

### Observability

`metrics --tokens` gains the count of blocking findings by class per week. Metric `unanswered_subjects_passed`:
- Baseline: not measurable; the review schema has no subjects (2026-12-09).
- Target: 0 reviews ending `pass` with a blocking subject finding, from landing.
- Guard: review send-backs per change rise by at most 0.1 against the two weeks before landing.

### Second and third step

The later classes land as data in their own changes. A class reused by a lane review could be exported to the `lagrange-reviewer` skill as text, generated from the same map.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/turn/review.ex:28-61`,
`packages/lagrange_loop/lib/lagrange/loop/turn/review.ex:215-244`,
`openspec/changes/check-access-in-every-review-and-task-record/design.md`.
