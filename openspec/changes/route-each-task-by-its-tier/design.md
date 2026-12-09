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
- **Sonnet writes the code the spec already describes; opus thinks.** A task that names its files and its scenario leaves the coder little to decide: what to write is in the spec, and the test proves it. Such a task is `standard`, on sonnet at `medium`: the owner judged `high` not worth its cost on sonnet (2026-12-09), and Sonnet 5.5's recalibrated levels start agentic coding at `medium`; the two-failure escalation to `deep` covers the tasks where `medium` falls short. `deep` (opus at `high`) keeps what needs judgement: `critical` changes, guarded paths and tasks the spec leaves open. Opus's intelligence moves to the planner (opus `high`), whose task text is what lets sonnet succeed, and to the review of sonnet's code (next decision). In the week to 2026-12-08 the reviewer ran 81 turns against 1385 coder turns, so the review's model is a small share of spend.
- **The reviewer is never the model that wrote the code.** Config load already refuses a reviewer on the coder's or the planner's model (`packages/lagrange_loop/lib/lagrange/loop/config.ex:845-856`), and today's reviewer is the fallback entry, sonnet, reviewing opus code. One opus reviewer for every change would break that rule for `deep` changes. So the review follows the highest tier any covered task last ran at: `deep` or untiered keeps the reviewer entry (sonnet unless set), `standard` gets `standard_reviewer` (opus `medium`, `high` for `critical`), and `gate`/`mechanical`-only gets `light_reviewer` (sonnet, `brief-thin-tasks-for-sonnet`). The planner stays opus beside a `deep` opus coder; the planner-vs-coder check stays as it is, against the radius coder entry.
- **Why `high`, not `xhigh`, for `deep`.** `xhigh` buys thinking tokens on every call of a long session; no measured task needed it. A `deep` task that fails twice goes to the stuck-task path of `coding-loop/FR-004`, not to a costlier setting.
- **Haiku for `mechanical`.** Docs, seeds, settings and prompt text need no judgement; two failed checks move such a task to sonnet. The current coder runs at effort `medium` (40 of 40 newest coder transcripts on 217, 2026-12-09), so `medium` on haiku and on sonnet keeps the effort level and changes only the model. Haiku above 100K context costs 0.50/2.50 per MTok against sonnet's 2/10, still four times cheaper, so no context cap is set for it; `give-loop-coders-a-haiku-scout-and-a-stable-prefix` lowers the session budget and `price-each-call-by-its-model` counts calls above 100K.
- **Escalation climbs one tier, counted from the event log.** Two failed checks already move `mechanical` up (`FR-1952`); the same rule for `standard` to `deep` raises effort where the model struggled, without a person. Today's repair escalation compares models (`runner.ex` `repair/6`), which breaks once two tiers may name one model; the count is per task and per tier, read from the event log so a restart keeps it, and the climb comes before the `repairs:` limit can end the task.
- **The short-window fallback never moves a task up in price.** `coding-loop/FR-1877` moves `{kind: mechanical}` tasks to a cheaper model when the five-hour window runs short. It now reads the tier, applies to `gate` and `mechanical` only, and never picks a model dearer than the tier's; a haiku task has nothing cheaper to fall to and stays.
- **The mechanical key loses its default.** Today config fills `models: [mechanical:]` with `"sonnet"` (`packages/lagrange_loop/lib/lagrange/loop/config.ex:801`), which would shadow the tier table's haiku. Only a key the product sets stands for the `mechanical` entry.
- **Gate commands run without a shell, from an allowlist.** A task line is planner text; running it through a shell would let a mistaken line delete a build. The runner takes the backticked commands of `Verify:`, runs them only when each is a `mix` task the checkout defines or `openspec validate`, with no `&&`, pipe or redirection, and gives anything else to a `mechanical` turn with a `gate_text` event. Every gate task of this change set carries a `Verify:` line in that form.
- **Batches end at a tier change, in task order.** Reordering tasks would break the dependencies authors write by order. Model change costs a fresh cache prefix (about 15 k tokens written), so the planner is asked to group same-tier tasks when order allows; nothing enforces it.
- **`--model` keeps working for `standard`.** It is the operator's knob for a rehearsal; it replaces the `standard` entry and untiered coder turns, and no longer flattens the table: the planner, reviewers, scout, brief, `deep` and `mechanical` ignore it. Nothing on 217 passes it (`lagrange-loop-*.service` units and `loop-start.sh` read on 2026-12-09).
- **`{kind:}` goes.** It has no user; the tier answers the same question.

## Risks / Trade-offs

- [`standard` on sonnet or `mechanical` on haiku fails more often] -> two failed checks escalate one tier; `FR-2159` shows the first-pass share per tier, and a product moves a tier back up in one line of `.gatehouse.exs`.
- [A task names a file and a scenario but is hard] -> the planner or author marks it `deep`, which the rule never overwrites; escalation catches the rest.
- [A rule tiers a hard task `mechanical`] -> only `{no-behavior:}` and doc/seed/settings-only tasks qualify; their checks are the same gates, and escalation catches the rest.
- [The gate runner ticks a task whose commands are not the real gate] -> the task's own commands run; the lane's commit still runs precommit (`coding-loop` gate rule), so a missed step is refused at commit.
- [A backticked marker in a task's prose (`{tier:}` quoted in a sentence) is read as the task's marker] -> backticked braces are text (`verification/FR-9144/S3`); two markers of one key give a readiness warning.
- [A task names no path and no scenario] -> it is `deep` (`verification/FR-9145/S1`, task 2.4), never `mechanical` by an empty "all paths are docs".
- [Model changes between batches cost a fresh cache prefix] -> about 15 k tokens written per change of model; the planner keeps same-tier tasks adjacent, and `metrics --tokens` shows writes per closed task.
- [The opus reviewer of `standard` work costs more than today's sonnet reviewer] -> 81 review turns a week against 1385 coder turns; the guard below watches review send-backs.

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

Unknown or missing tier: the task runs on the radius's coder entry, as today. A gate command that cannot start: the task goes to a `standard` turn.

### Security and tenancy

`deep` is the default for `critical` changes and guarded paths. No review runs on the model that wrote most of the code it reviews; config load refuses such settings. Gate commands run without a shell and only from the allowlist.

### Public interface

`openspec: [tiers:]`, `loop: [tiers:]`, `loop: [models: [standard_reviewer:]]`, `mix gatehouse.openspec.tier`, `{tier:}` values, role `runner` in `turn` events, the `gate_text` event. Additive but for `{kind:}`, which has no user.

### Observability

The launch record names the tier, model and effort of each turn; `metrics --tokens` gives the per-tier lines, counting role `coder` only.

Metric `coder_turn_share_off_opus`, from `metrics --tokens --days 7` on 217:
- Baseline: 98% of main-chain calls on opus (16132 of 16427 non-synthetic, week to 2026-12-09); 586 gate-run tasks each spent a model turn; about $767 a week at list price.
- Target: within two weeks of landing, at least half of coder turns on sonnet or haiku, `gate` tasks spend no model turn, and weighted tokens per closed task fall against the 2026-12-09 figures.
- Guards: first-pass share per tier within 10 points of the baseline week's; at most 20% of `standard` tasks escalate to `deep`; review send-backs per change do not rise. A guard broken two weeks running moves that tier's entry back up in `.gatehouse.exs` and is recorded in this change's follow-up.

### Second and third step

After a week of `FR-2159` lines: move `mechanical` to `low` effort if its first-pass share holds, or to sonnet if it does not; then decide on a classifier for `standard`.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2712-2729`,
`packages/lagrange_loop/lib/lagrange/loop/config.ex:845-856`,
`packages/lagrange_loop/lib/lagrange/loop/launch_window.ex:85-130`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex:98-102`.
