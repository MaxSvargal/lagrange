## Why

Owner, 2026-12-09 (translated): "We need a task to mark tiers and a requirement in gatehouse openspec. Every project is set up for this by default, and products can override the settings in `.gatehouse.exs`." On effort per role: "it should be done, perhaps in the specs." On the first draft's defaults: "we have not moved load from Opus to Sonnet. I expect about half the code, or more, written on sonnet, and more use of haiku; once the specs are written it takes little intelligence."

`coding-loop/FR-1952` runs a task marked `{tier: mechanical}` on sonnet (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2712-2729`), but almost no task carries the marker. Open tasks on 2026-12-09 (`git grep` over `openspec/changes/*/tasks.md`):

| Repository | Open tasks | `{tier:` | `{no-behavior:` | gate-run tasks |
|---|---|---|---|---|
| Lagrange | 3659 | 15 | 1163 | 565 |
| RESHER | 5214 | 4 | 11 | 3 |
| Axonn | 278 | 0 | 86 | 18 |

So nearly every task runs on the radius's coder model at the CLI's default effort: in the Lagrange loop on 217 over 2026-12-02 to 2026-12-08, 1351 coder turns ran on opus and 34 on sonnet (`mix lagrange.loop metrics --tokens --days 7`), and each of the 40 newest coder transcripts reads `claude-opus-5-5` at effort `medium`. The account was held on its seven-day limit for 4923 minutes that week. The closing gate-run task runs on that model too, though it needs no model at all. Three markers name the same idea and none is used: `{kind:}` (`packages/lagrange_loop/lib/lagrange/loop/launch_window.ex:85-130`, 0 uses), `{class:}` (approved `pick-the-model-and-effort-by-task-class`, never started, 0 of its tasks done) and `{tier:}` (15 uses). Nothing checks a marker's value, nothing writes one, and `--model` on `mix lagrange.loop run` overrides the tier (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2725`).

## What Changes

- **`verification/FR-9144`: a task's tier is a checked marker.** `openspec: [tiers:]` names the tiers, default `[:gate, :mechanical, :standard, :deep]`; a product may add or drop names in its `.gatehouse.exs`. `mix openspec.check` reports a `{tier: NAME}` whose name the settings do not list; a task with no tier is a warning in `Gatehouse.OpenSpec.Ready`, like a missing `{tokens: N}`.
- **`verification/FR-9145`: tiers are written, not hand-typed.** `Gatehouse.OpenSpec.Tier.assign/2` gives an open task without a tier one by rules over its text and the change: the closing gate-run task `gate`; a task in a `critical` change, or one naming a path of `openspec/guards.txt`, a scenario of a capability in `openspec: [deep_capabilities:]` or a tenant field of `openspec: [tenant_fields:]` (default `tenant_id`), `deep`, raising a lower tier its author wrote; a `{no-behavior:}` task or one whose named paths are all docs, seeds or settings `mechanical`; a task that names a file and a scenario id (the spec already says what to write and how it is proved) `standard`; any other task `deep`. On 2026-12-09 these rules give Lagrange's 3675 open tasks 15% `gate`, 16% `mechanical`, 37% `standard` and at most 30% `deep` (a task's scenario on an indented line is not counted, so `deep` is an upper bound). `mix gatehouse.openspec.approve` writes the tiers into `tasks.md` in its approval commit; `mix gatehouse.openspec.tier [CHANGE...] [--write]` prints or writes them for changes already approved. An author's or planner's tier is never lowered. RESHER 231/1.1 (2026-12-09) shows why tenant and access work goes to `deep`: sonnet built a system actor whose company may be `nil` and silently narrowed design decision D1; opus stopped on the same task and named the conflict.
- **`coding-loop/FR-2157`: one table maps a tier to a model and effort.** `loop: [tiers: [NAME: entry]]`, where an entry is a model entry of `coding-loop/FR-022` or a radius keyword of entries. Platform defaults: `gate: :runner`, `mechanical: [model: "haiku", effort: "medium"]`, `standard: [model: "sonnet", effort: "medium"]`, `deep: [model: "opus", effort: "high"]`; a product overrides any key (a radius keyword naming some radii takes the rest from the default), and a tiered task's entry wins over `models: [coder:]`, which stays the entry of untiered tasks. The planner defaults to `[model: "opus", effort: "high"]`: its text is what lets sonnet write the code. The review never runs on the model that wrote the code: a change with `deep` or untiered tasks keeps today's reviewer entry (sonnet), a `standard` change gets `standard_reviewer` (opus `medium`, `high` for `critical`), a `gate`/`mechanical`-only change gets the light reviewer of `brief-thin-tasks-for-sonnet`. `coding-loop/FR-1952`'s `mechanical` default moves from sonnet to haiku, and `models: [mechanical:]` stands for it only when a product sets it. A batch holds tasks of one tier; a tier change ends it. Two failed checks on a tier, counted from the event log, move a task one tier up (`mechanical` to `standard`, `standard` to `deep`) before the repair limit. The short-window fallback of `launch_window.ex` reads the tier (`gate` and `mechanical` may fall back, never to a dearer model) and `{kind:}` goes. `--model` replaces the `standard` model and untiered coder turns only.
- **`coding-loop/FR-2158`: a `gate` task runs with no model.** The runner runs the task's `Verify:` commands itself, without a shell and only when each is a `mix` task the checkout defines or `openspec validate`; green ticks it with their output as the note, red hands the output to a `standard` turn of the same task, and any other text goes to a `mechanical` turn with a `gate_text` event.
- **`coding-loop/FR-2159`: figures per tier.** `metrics --tokens` (`coding-loop/FR-2107`) adds the tier and role to each row and, per tier over its last 20 closed tasks, the weighted tokens and cost per closed task, the first-pass share and the escalations, counting coder turns only.

Supersedes `pick-the-model-and-effort-by-task-class` (`coding-loop/FR-164` to `FR-167`): its class becomes the tier, its per-class entry the tier table, its per-class status the per-tier figures; its lane part (`FR-167`) is left out (Non-Goals). Task 1.1 removes that change and repoints the changes that cite it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spec-process`: `verification/FR-9144`, `verification/FR-9145` (added).
- `coding-loop`: `coding-loop/FR-2157` to `coding-loop/FR-2159` (added), `coding-loop/FR-1952` (modified: the `mechanical` default is haiku).

## Non-Goals

- A model name or effort level in a spec or task. A spec names a tier; which model serves a tier changes with every model release and lives in `.gatehouse.exs`.
- A per-task `{effort:}` marker. One table per tier is enough until the per-tier figures show a tier whose tasks differ.
- A model-based classifier at approve. The rules above cover the measured classes (gate runs, no-behaviour tasks, critical changes); a classifier waits for the per-tier figures to show `standard` tasks that pass on `mechanical`.
- Tiers in orchestrator lanes (`FR-167` of the superseded change, `route-each-task-to-the-cheapest-model-that-passes`). Lanes start from `mix gatehouse.lane.new` and are their own change.
- Splitting a change by tier. Tiers are per task; a change stays one unit of review.

## Metric

- `coder_turn_share_off_opus` and weighted tokens per closed task per tier (`coding-loop/FR-2159`). Baseline: 19 of 9151 open tasks in three repositories carry a tier; 586 gate-run tasks spend a model turn each; 98% of the Lagrange loop's main-chain calls ran on opus in the week to 2026-12-09 (about $767 at list price). Target: at least half of the coder turns on sonnet or haiku, every open task of an approved change carries a tier, `gate` tasks spend no model turn, and weighted tokens per closed task fall. Guards: first-pass share per tier within 10 points of the baseline week, at most 20% of `standard` tasks escalating, no rise in review send-backs. Details in design.md, Observability.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec.ex` (`tiers:` setting), new `packages/gatehouse_openspec/lib/gatehouse/open_spec/tier.ex`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex`, new `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.tier.ex`, the `openspec.check` tree check.
- `packages/lagrange_loop/lib/lagrange/loop/config.ex` (`tiers:` table and defaults), `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (`coder_entry/2`, batching, escalation, gate tasks), `packages/lagrange_loop/lib/lagrange/loop/launch_window.ex`, `packages/lagrange_loop/lib/lagrange/loop/tokens.ex`.
- Products: none must change; `.gatehouse.exs` may override `openspec: [tiers:]` and `loop: [tiers:]`. Lagrange, RESHER, Axonn and Reelsberry get their open tasks tiered by task 4.1.
