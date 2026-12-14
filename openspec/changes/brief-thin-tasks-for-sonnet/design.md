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
- **A thin task is what the warning names.** The brief and `verification/FR-9146` share one definition, built on the path and scenario patterns of `verification/FR-9145`, so a warned task is exactly a task the brief may take.
- **The runner checks the edit, not the model.** The brief turn may write anything; the runner keeps it only if `tasks.md` alone changed, only the picked task, with every old word kept and a tier of `standard` or `deep`. A model that rewrites another task or lowers to `mechanical` loses its edit, not the change.
- **Two attempts, then deep.** A limit refusal or a failed turn may be bad luck, so one retry; after that the brief costs more than it saves and the coder runs on `deep`, as it would without this change. Attempts are counted from the `brief` and `brief_rejected` events.
- **`{briefed:}` doubles as the author's pin.** An author who wants a thin task kept on opus writes `{briefed: REASON}`; no second marker.
- **Sonnet reviews haiku's work.** The reviewer must be stronger than the coder it reviews; for `gate` and `mechanical` tasks that coder is the runner or haiku, so sonnet at `medium` is enough. A change with any `standard`, `deep` or untiered task takes the entry `route-each-task-by-its-tier` picks for its highest tier (opus for `standard`, today's sonnet reviewer for `deep`, never the model that wrote the code); a task counts at the last tier it ran at, so a `mechanical` task escalated to `standard` gets the opus `standard_reviewer`.
- **The brief lands with the task's commit.** A commit of its own would run the pre-commit gate mid-lane and break the lane's one-commit rule; the edit stays in the worktree and lands with the task commit, and a turn that restarts in the same worktree reads it from there. The light reviewer must differ from the `mechanical` entry's model, the same independence rule the reviewer has.

## Risks / Trade-offs

- [The brief re-tiers a hard task `standard`] -> two failed checks escalate it back to `deep` (`FR-2157`); `FR-2159` shows the first-pass share of briefed tasks apart.
- [The brief edits text the owner wrote] -> it appends detail and the tier marker; it does not remove words. The edit is in the change's commit and visible in review.
- [A sonnet reviewer misses a defect in a `mechanical` change] -> those changes touch docs, seeds, settings and prompt text; their gates still run, and the lane's commit still runs precommit. Guard below: send-backs found after a light review.
- [The thin warning floods readiness for the old open tasks] -> it is a warning, shown where the `{tokens: N}` warning already is; old approved tasks are the brief turn's job.
- [A brief turn runs long] -> it runs under the planner entry's `max_turns:` and `max_budget_usd:`; a turn that hits them fails and the task stays `deep`.
- [A brief keeps `deep` and still costs a turn] -> counted under tier `brief`; if briefs that keep `deep` exceed half of all briefs, the brief is not paying and `loop: [brief: false]` is the fallback.

## Forward review

### Related changes

- `declare-each-turn-kind-once`, `check-every-verdict-by-its-subjects`: depended on. The brief and the light reviewer land as turn kinds, and the brief answers through the subjects schema.
- `route-each-task-by-its-tier`: depends; supplies the tiers, the planner entry and the per-tier figures.
- `give-loop-coders-a-haiku-scout-and-a-stable-prefix`: depends; supplies the scout.
- `price-each-call-by-its-model`: related; its cost per turn measures whether the brief pays.

### Options

Two-way door: `loop: [brief: false]` turns the brief off; the warning is a warning; `light_reviewer` can be set to any entry other than the `mechanical` model.

### Load and time budget

One extra planner turn per thin `deep` task, at most once per task; one readiness pass per check.

### Complexity

O(tasks) for the warning; one turn per briefed task.

### Resource bounds

The brief turn runs under the planner's session and context walls.

### Recursion and re-entry

A briefed task is no longer thin (it names a file and a scenario), so it is never briefed again. A task the brief could not fill keeps `deep` and gets the `{briefed:}` marker, which also stops a second brief. A failed or rejected brief leaves no marker, so the attempt count from the event store bounds it at two.

### Failure and degraded mode

A brief turn that fails or is refused by a limit: the task runs on `deep` as it would without this change.

### Security and tenancy

`critical` changes and guarded paths are excluded from the brief; the review of any change with `standard`, `deep` or untiered tasks follows `route-each-task-by-its-tier`, never on the model that wrote the code.

### Public interface

`:thin` readiness warning; `loop: [brief:]`, `loop: [models: [light_reviewer:]]`; `{briefed:}` task marker; role `brief` in `turn` events. Additive.

### Observability

The `turn` event names role `brief`; `brief_rejected` names the task and the failed check; `coding-loop/FR-2159` figures count brief tokens under tier `brief` and show briefed tasks apart.

Metric `weighted_tokens_per_closed_task`, read from `coding-loop/FR-2159` figures (and `cost_usd_per_closed_task` once `price-each-call-by-its-model` lands):
- Baseline: in the seven days to 2026-12-09 on 217, 16132 of 16427 model calls ran on opus (98%); reviews ran on the fallback entry, sonnet, as `independent!` requires (`packages/lagrange_loop/lib/lagrange/loop/config.ex:845-856`). The figure per closed task is taken from the first week after `route-each-task-by-its-tier` lands, before the brief is turned on.
- Target, two weeks after landing: `deep` coder turns fall to half of that week's share; the median of brief tokens plus the briefed task's coder tokens is below the median `deep` task's; reviews of `gate`/`mechanical`-only changes run no opus turn.
- Guards: the first-pass share of briefed `standard` tasks stays within 10 points of other `standard` tasks; at most 20% of briefed tasks escalate back to `deep`; `brief_rejected` stays under 10% of brief turns; review send-backs on changes the light reviewer passed, found later by a gate or the next review, stay at or below those of opus-reviewed changes. A guard broken two weeks running turns the brief or the light reviewer off by setting, not by code.

### Second and third step

If briefed `standard` tasks pass as often as others, brief at approval for every thin task, not only at pick-up.

### Grounding

`packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex:98-102`,
`packages/lagrange_loop/lib/lagrange/loop/config.ex:96`,
`packages/lagrange_loop/lib/lagrange/loop/config.ex:800`,
`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:525-560`.
