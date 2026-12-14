## Context

Two reviewers judge a change:
- the loop reviewer, prompted from `packages/lagrange_loop/lib/lagrange/loop/finish.ex:40-45`, which names the proposal, tasks, specs and contract but not `design.md`;
- the `lagrange-reviewer` skill in a lane review, whose section 2 reads the design but asks nothing of its decisions.

`check-access-in-every-review-and-task-record` (`coding-loop/FR-1630`) gives both a per-subject access checklist and makes the runner block on a missing answer. This change adds two subject kinds to that checklist.

## Evidence

- RESHER 231/1.1, 2026-12-09: the sonnet coder left `tenant_id` out of `@enforce_keys`, against D1. The opus reviewer blocked, but only on the coder's own note in the hand-back.
- The same review rated a `nil` company accepted by `for_register/2` non-blocking. The fix and its test came from a person's read of the diff.

## Decisions

- **Subjects come from the task text and the diff, not from a model.** The runner lists the `D<n>` ids the covered tasks cite, and the tenant fields the diff adds or changes, by name match against `openspec: [tenant_fields:]` (the setting `route-each-task-by-its-tier` adds). The reviewer judges each one; the runner checks only that each got an answer.
- **A departure blocks, it does not escalate by default.** The repair run either meets the decision or writes an SCR. Only a departure that touches access or tenancy goes to the person, through the escalation path of `coding-loop/FR-1630`.
- **The skill text lands first.** It is prose the orchestrator's lane reviews read today; the runner change follows in task 1.1.

## Risks / Trade-offs

- [A task cites a decision only in passing] -> it is still a subject. A `met` answer with a file and line is cheap.
- [A tenant field under another name] -> a product lists it in `tenant_fields`.

## Forward review

### Related changes

- `check-every-verdict-by-its-subjects`: depended on. The decision and tenant_field checklists are subject classes of that schema.
- `check-access-in-every-review-and-task-record`: depends. It adds the checklist and the blocking rule this change extends.
- `route-each-task-by-its-tier`: depends. It adds `openspec: [tenant_fields:]`.
- `check-a-task-is-ready-before-its-turn`: independent. Its triage catches a decision that cannot hold before coding; this change catches a departure after.

### Options

Two-way door: the subjects are prompt lines and verdict fields. Dropping them returns the prompt of `coding-loop/FR-1630`.

### Load and time budget

One `git diff` the prompt already reads, and one scan of the covered tasks: under 50 ms per review. The prompt grows by one line per subject.

### Complexity

Linear in the covered tasks and the diff's lines.

### Resource bounds

No new process or file. Subjects are bounded by the cited ids and changed fields.

### Recursion and re-entry

A block sends the change to the existing repair run; its count bound is unchanged.

### Failure and degraded mode

A verdict that cannot be parsed is handled as today (`unknown`). A missing answer is a blocking finding, never a pass.

### Security and tenancy

It raises tenant checks: a nullable tenant field blocks the review.

### Public interface

- The verdict answers `met`, `scr`, `departed` for decisions and `met`, `missing` for tenant fields.

### Observability

Metric `review_missed_design_departures`, counted from SCRs and fixes that cite a decision after landing:
- Baseline: 1 on 2026-12-09.
- Target: 0 over 21 days.
- Guard: send-backs per change rise by at most 20%, from `reviewed` events.

### Second and third step

If departures stay at 0, the decision subjects can drop for `mechanical` tasks.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/finish.ex:40-45`,
`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/SKILL.md` section 2.
