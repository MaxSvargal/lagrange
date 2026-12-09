## Context

The loop picks a coder entry per role and blast radius (`coding-loop/FR-022`, `packages/lagrange_loop/lib/lagrange/loop/config.ex`), with one exception: `{tier: mechanical}` runs on `loop: [models: [mechanical:]]` (`coding-loop/FR-1952`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2712-2729`). Effort reaches the CLI as `--effort` when an entry names one (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:380`); no default entry does. Task markers are parsed once by `Gatehouse.OpenSpec.Tasks` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/tasks.ex:12`) and read by both packages.

## Evidence

- Open tasks, 2026-12-09, `git grep` over `openspec/changes/*/tasks.md`: Lagrange 3659 (15 `{tier:`, 1163 `{no-behavior:`, 565 with a reason starting `gate`), RESHER 5214 (4, 11, 3), Axonn 278 (0, 86, 18).
- `{kind:}`: one reader, `packages/lagrange_loop/lib/lagrange/loop/launch_window.ex:92`, no task carries it. `{class:}`: specified by `pick-the-model-and-effort-by-task-class`, approved 2026-11-06, 0 tasks done.
- Loop transcripts on 217 (orchestrator, 2026-12-08): coder sessions run opus with no `--effort`; one session per batch of up to 6 tasks; the first call of a session writes about 14.5 k tokens to the cache, later calls read 96%.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2725`: `st.coder` (from `--model`) replaces the model of every role, the mechanical tier included.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2813` (`join_refusal`): a session already keeps one model, so a batch of mixed tiers splits today by refusal rather than by rule.

## Goals / Non-Goals

Goals: one marker, checked and written by the process; one table in the platform with defaults every product gets; a product changes models in `.gatehouse.exs` only; the gate-run task costs no model turn; per-tier figures to tune the table from. Non-goals: proposal.md.

## Decisions

- **Abstract tier in the spec, model in the settings.** A spec outlives a model release; `opus`/`sonnet` and effort levels change monthly. The tier says how hard the task is, the table says what that costs today.
- **Rules, not a model, assign tiers.** The three measured classes (gate runs, no-behaviour tasks, critical changes) are visible in text. A rule is free, deterministic and testable; a classifier is a later change once `FR-2159` shows misplaced tasks.
- **Escalation climbs one tier.** Two failed checks already move `mechanical` up (`FR-1952`); the same rule for `standard` to `deep` raises effort where the model struggled, without a person.
- **Batches end at a tier change, in task order.** Reordering tasks would break the dependencies authors write by order. Model change costs a fresh cache prefix (about 15 k tokens written), so the planner is asked to group same-tier tasks when order allows; nothing enforces it.
- **`--model` keeps working for `standard`.** It is the operator's knob for a rehearsal; it no longer flattens the table. Nothing on 217 passes it (`lagrange-loop-*.service` units and `loop-start.sh` read on 2026-12-09).
- **`{kind:}` goes.** It has no user; the tier answers the same question.

## Risks / Trade-offs

- [`mechanical` on sonnet fails more often] -> two failed checks escalate; `FR-2159` shows the first-pass share per tier, and a product moves `mechanical` back to opus in one line.
- [A rule tiers a hard task `mechanical`] -> only `{no-behavior:}` and doc/seed/settings-only tasks qualify; their checks are the same gates, and escalation catches the rest.
- [The gate runner ticks a task whose commands are not the real gate] -> the task's own commands run; the lane's commit still runs precommit (`coding-loop` gate rule), so a missed step is refused at commit.

## Forward review

### Related changes

- `pick-the-model-and-effort-by-task-class`: superseded; task 1.1 removes it and repoints `keep-loop-agents-silent-until-the-handoff`, `record-agent-work-in-one-event-shape` and `report-cost-speed-and-quality-each-week`, which cite it.
- `route-turns-by-measured-results`: related; its cell's "task class" becomes the tier.
- `route-each-task-to-the-cheapest-model-that-passes`: related; orchestrator dispatches, not loop tasks.
- `measure-token-use-cache-reuse-and-limit-windows`: `FR-2159` extends its report.
- `give-loop-coders-a-haiku-scout-and-a-stable-prefix`: independent; it cuts tokens inside a turn, this picks the turn's model.

### Options

Two-way door: markers are text in `tasks.md`, the table is a setting; removing the table returns every task to its radius entry.

### Load and time budget

Tier assignment reads `tasks.md` and `guards.txt` once per change at approval; the gate tier saves one session start (about 15 k cached tokens and one opus turn) per gate task.

### Complexity

O(tasks) per assignment and per batch formation.

### Resource bounds

One marker per task line; one setting key per package.

### Recursion and re-entry

Assignment skips tasks that carry a tier, so a second run writes nothing.

### Failure and degraded mode

Unknown or missing tier: the task runs on `standard`, as today. A gate command that cannot start: the task goes to a `standard` turn.

### Security and tenancy

`deep` is the default for `critical` changes and guarded paths; no tier lowers a review. The reviewer's entry is not tiered.

### Public interface

`openspec: [tiers:]`, `loop: [tiers:]`, `mix gatehouse.openspec.tier`, `{tier:}` values, role `runner` in `turn` events. Additive but for `{kind:}`, which has no user.

### Observability

The launch record names the tier, model and effort of each turn; `metrics --tokens` gives the per-tier lines.

### Second and third step

After a week of `FR-2159` lines: move `mechanical` to `low` effort or `haiku` if its first-pass share holds, or back to opus if it does not; then decide on a classifier for `standard`.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2712-2729`,
`packages/lagrange_loop/lib/lagrange/loop/launch_window.ex:85-130`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex:98-102`.
