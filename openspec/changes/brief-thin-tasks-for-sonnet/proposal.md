## Why

Owner, 2026-12-09 (translated), on "opus plans, sonnet writes": "Good. Is that done in the specs or separately at the start?" and "Readiness rule for the planner. More haiku. Limits: OK, apply."

`route-each-task-by-its-tier` sends a task to sonnet (`standard`) when its text names a file and a scenario id, because then the spec already says what to write and the test proves it; every other non-gate, non-mechanical task goes to opus (`deep`). On 2026-12-09 that rule leaves up to 30% of Lagrange's open tasks on `deep`, and most of them are `deep` only because their text is thin: a task line that says "add the hold per model" without the file or the scenario. Opus then spends its first calls finding what a planner could have written once. Nothing today tells the planner a task is thin (`packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex:98-102` warns only for a missing `{tokens: N}`), and nothing fills it in before the coder starts.

The reviewer runs on one entry for every change (`packages/lagrange_loop/lib/lagrange/loop/config.ex:800`, the fallback entry, sonnet), and `route-each-task-by-its-tier` moves the review of `standard` work to opus. A change whose tasks were all docs, seeds or gate runs written by haiku needs neither: a sonnet reviewer is stronger than a haiku coder and is enough.

## What Changes

- **`verification/FR-9146`: a thin task is a readiness warning.** `Gatehouse.OpenSpec.Ready` warns for an open task that is not `{no-behavior:}`, not tiered `gate` or `mechanical`, and whose text names no repository file path or no scenario id. The planner prompt asks for both on each task it writes. This is the "in the specs" half: most tasks get their detail when they are written, at no extra turn.
- **`coding-loop/FR-2164`: a brief turn fills in a thin `deep` task at the start.** When the loop picks a `deep` task that is thin, in a change that is not `critical` and names no guarded path, it first runs one planner-entry turn with the scout of `coding-loop/FR-2160`. The turn appends the files, functions and scenario ids to the task's text in `tasks.md` and, when that leaves little to decide, re-tiers it `standard`; otherwise it keeps `deep` with the briefed marker and a reason. The runner keeps the edit only if it touched that task alone and removed no word; a task is briefed at most twice. The brief stays in the worktree and lands with the task's own commit, so it adds no commit and retries, escalations and the review reuse it. This is the "at the start" half, for tasks the planner left thin.
- **`coding-loop/FR-2165`: the reviewer follows the change's tiers.** A review whose tasks all last ran at `gate` or `mechanical` (escalations count) launches on `loop: [models: [light_reviewer:]]`, default `[model: "sonnet", effort: "medium"]`; any other review takes the entry `FR-2157` picks for its highest tier.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spec-process`: `verification/FR-9146` (added).
- `coding-loop`: `coding-loop/FR-2164`, `coding-loop/FR-2165` (added).

## Non-Goals

- Haiku for the brief. The brief decides what the coder writes; a wrong brief costs a sonnet turn plus an escalation. Haiku stays on the scout inside the brief turn (it gathers the files), on `mechanical` tasks and on the scout of coder turns.
- Haiku triage of red gate output. `Lagrange.Loop.Prompt.red_commit/2` already turns red output into findings deterministically (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:525-560`); a model turn would add cost for no new information.
- Briefing `critical` changes or guarded paths. They stay `deep` with opus from the first call.
- Refusing a thin task at approval. A warning keeps the owner's draft moving (the user rule); the brief turn repairs it later.

## Metric

- `weighted_tokens_per_closed_task` from `coding-loop/FR-2159`. Baseline: up to 30% of Lagrange's open tasks are `deep` by rule (`route-each-task-by-its-tier` design); 98% of model calls on 217 in the week to 2026-12-09 ran on opus. Target: `deep` coder turns fall by half within two weeks of landing, brief plus coder tokens of a briefed task stay below a `deep` task's median, and reviews of `gate`/`mechanical`-only changes spend no opus turn. Guards: first-pass share of briefed `standard` tasks within 10 points of other `standard` tasks, at most 20% of them escalating back, and no rise in defects found after a light review. Details in design.md, Observability.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex` (the `:thin` warning).
- `packages/lagrange_loop/lib/lagrange/loop/prompt.ex` (planner asks for file and scenario; the brief prompt), `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (the brief turn before a thin `deep` task, reviewer entry by tier), `packages/lagrange_loop/lib/lagrange/loop/config.ex` (`light_reviewer` role and default).
- Products: none must change; `.gatehouse.exs` may set `loop: [models: [light_reviewer:]]` or `loop: [brief: false]`.
