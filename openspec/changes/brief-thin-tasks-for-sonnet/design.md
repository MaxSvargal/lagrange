## Context

`route-each-task-by-its-tier` (`verification/FR-9145`) tiers a task `standard` when it names a file and a scenario id and `deep` otherwise. `give-loop-coders-a-haiku-scout-and-a-stable-prefix` (`coding-loop/FR-2160`) gives a coder a read-only haiku subagent. The planner writes `tasks.md` from the prompt in `packages/lagrange_loop/lib/lagrange/loop/prompt.ex`; readiness warnings live in `packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex` (the `{tokens: N}` warning at line 101). The reviewer entry is chosen in `packages/lagrange_loop/lib/lagrange/loop/config.ex:800`.

## Evidence

- Rule dry run in `route-each-task-by-its-tier` proposal: Lagrange's 3675 open tasks, 37% `standard`, at most 30% `deep`.
- Coder transcripts on 217 (2026-12-08): the first calls of a coder session are reads and greps that locate the files a task concerns.
- Prices (claude-api reference, 2026-11-03): opus 5.5 $4/$20 per MTok, sonnet 5.5 $2/$10, haiku 5.5 $0.10/$0.50 up to 100K context. A brief turn on opus with a haiku scout costs about one short opus turn; it pays when the task then runs on sonnet instead of opus, and every retry and escalation reuses it.

## Goals / Non-Goals

Goals: detail written once, by the planner, where it is cheapest; a fallback for tasks left thin; reviews sized to what they review. Non-goals: proposal.md.

## Decisions

- **Specs first, start second.** The planner already writes every task; asking it for the file and scenario costs a few output tokens per task. The brief turn exists for tasks written before this rule and for those the planner still leaves thin.
- **The brief writes into `tasks.md`.** A brief kept only in the coder's prompt would be paid again on every retry, escalation and review. Text in the task line is the one place all of them read, and the owner can see and correct it.
- **The brief decides the tier.** Only a model that has read the code can tell whether the detail leaves little to decide. It may re-tier `deep` to `standard` or keep `deep`; it never lowers to `mechanical`, and it never touches a `critical` change or a guarded path.
- **Planner entry for the brief.** The brief is planning; it uses the planner entry of `FR-2157` (`opus`/`high` by default) and the haiku scout for the reads.
- **Sonnet reviews haiku's work.** The reviewer must be stronger than the coder it reviews; for `gate` and `mechanical` tasks that coder is the runner or haiku, so sonnet at `medium` is enough. A change with any `standard` or `deep` task keeps the opus reviewer.

## Risks / Trade-offs

- [The brief re-tiers a hard task `standard`] -> two failed checks escalate it back to `deep` (`FR-2157`); `FR-2159` shows the first-pass share of briefed tasks apart.
- [The brief edits text the owner wrote] -> it appends detail and the tier marker; it does not remove words. The edit is in the change's commit and visible in review.
- [A sonnet reviewer misses a defect in a `mechanical` change] -> those changes touch docs, seeds, settings and prompt text; their gates still run, and the lane's commit still runs precommit.

## Forward review

### Related changes

- `route-each-task-by-its-tier`: depends; supplies the tiers, the planner entry and the per-tier figures.
- `give-loop-coders-a-haiku-scout-and-a-stable-prefix`: depends; supplies the scout.
- `price-each-call-by-its-model`: related; its cost per turn measures whether the brief pays.

### Options

Two-way door: `loop: [brief: false]` turns the brief off; the warning is a warning; `light_reviewer` can be set to the opus entry.

### Load and time budget

One extra planner turn per thin `deep` task, at most once per task; one readiness pass per check.

### Complexity

O(tasks) for the warning; one turn per briefed task.

### Resource bounds

The brief turn runs under the planner's session and context walls.

### Recursion and re-entry

A briefed task is no longer thin (it names a file and a scenario), so it is never briefed twice. A task the brief could not fill keeps `deep` and gets the `{briefed:}` marker, which also stops a second brief.

### Failure and degraded mode

A brief turn that fails or is refused by a limit: the task runs on `deep` as it would without this change.

### Security and tenancy

`critical` changes and guarded paths are excluded; the reviewer of any change with `standard` or `deep` tasks is unchanged.

### Public interface

`:thin` readiness warning; `loop: [brief:]`, `loop: [models: [light_reviewer:]]`; `{briefed:}` task marker; role `brief` in `turn` events. Additive.

### Observability

The `turn` event names role `brief`; `metrics --tokens` counts brief turns under the task's tier and shows briefed tasks apart.

### Second and third step

If briefed `standard` tasks pass as often as others, brief at approval for every thin task, not only at pick-up.

### Grounding

`packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex:98-102`,
`packages/lagrange_loop/lib/lagrange/loop/config.ex:96`,
`packages/lagrange_loop/lib/lagrange/loop/config.ex:800`,
`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:525-560`.
