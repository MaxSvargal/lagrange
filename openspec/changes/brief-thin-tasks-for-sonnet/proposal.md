## Why

Owner, 2026-12-09 (translated), on "opus plans, sonnet writes": "Good. Is that done in the specs or separately at the start?" and "Readiness rule for the planner. More haiku. Limits: OK, apply."

`route-each-task-by-its-tier` sends a task to sonnet (`standard`) when its text names a file and a scenario id, because then the spec already says what to write and the test proves it; every other non-gate, non-mechanical task goes to opus (`deep`). On 2026-12-09 that rule leaves up to 30% of Lagrange's open tasks on `deep`, and most of them are `deep` only because their text is thin: a task line that says "add the hold per model" without the file or the scenario. Opus then spends its first calls finding what a planner could have written once. Nothing today tells the planner a task is thin (`packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex:98-102` warns only for a missing `{tokens: N}`), and nothing fills it in before the coder starts.

The reviewer runs on one entry for every change (`packages/lagrange_loop/lib/lagrange/loop/config.ex:800`; opus by the `FR-2157` default), including a change whose tasks were all docs, seeds or gate runs written by haiku. A sonnet reviewer is stronger than a haiku coder and is enough for those.

## What Changes

- **`verification/FR-9146`: a thin task is a readiness warning.** `Gatehouse.OpenSpec.Ready` warns for an open task that is not `{no-behavior:}`, not tiered `gate` or `mechanical`, and whose text names no repository file path or no scenario id. The planner prompt asks for both on each task it writes. This is the "in the specs" half: most tasks get their detail when they are written, at no extra turn.
- **`coding-loop/FR-2164`: a brief turn fills in a thin `deep` task at the start.** When the loop picks a `deep` task that is thin, in a change that is not `critical` and names no guarded path, it first runs one planner-entry turn with the scout of `coding-loop/FR-2160`. The turn writes the files, functions and scenario ids into the task's text in `tasks.md` and, when that leaves little to decide, re-tiers it `standard`; otherwise it leaves it `deep`. The brief is committed with the change, so retries, escalations and the review reuse it. This is the "at the start" half, for tasks the planner left thin.
- **`coding-loop/FR-2165`: the reviewer follows the change's tiers.** A review whose tasks are all `gate` or `mechanical` launches on `loop: [models: [light_reviewer:]]`, default `[model: "sonnet", effort: "medium"]`; any other review keeps the reviewer entry of `FR-2157`.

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

- Today: up to 30% of Lagrange's open tasks are `deep` by rule (`route-each-task-by-its-tier` design), and every review runs on opus. Target: the share of `deep` coder turns falls by half within two weeks of landing, the first-pass share of re-tiered `standard` tasks (`coding-loop/FR-2159`) stays within 10 points of other `standard` tasks, and reviews of `gate`/`mechanical`-only changes spend no opus turn.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex` (the `:thin` warning).
- `packages/lagrange_loop/lib/lagrange/loop/prompt.ex` (planner asks for file and scenario; the brief prompt), `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (the brief turn before a thin `deep` task, reviewer entry by tier), `packages/lagrange_loop/lib/lagrange/loop/config.ex` (`light_reviewer` role and default).
- Products: none must change; `.gatehouse.exs` may set `loop: [models: [light_reviewer:]]` or `loop: [brief: false]`.
