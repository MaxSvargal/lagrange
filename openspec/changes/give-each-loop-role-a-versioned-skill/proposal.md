## Why

The owner asked on 2026-11-05: "Do we need skills for the loop's
agents, if that is good practice, or is it simpler to keep doing it as
now?" Today the know-how of two roles lives nowhere a session can load:

- **The lane rules are retyped into every brief.** One `git -C` per
  command, never chain a commit, never `--no-verify`, never a bare
  `git stash`, English only, gates before hand-back, the hand-back's
  shape, the budget: the orchestrator's lane playbook lists them as a
  brief's contents, and each lane brief restates them by hand. A rule
  missed in one brief is missed in that lane.
- **Reviewing a hand-back is a checklist in the orchestrator's
  playbook**, and the loop's reviewer gets its instructions from the
  prompt Lagrange assembles (`coding-loop/FR-019`). The same judgement
  has two texts that can drift, and neither can be evaluated alone.
- **Lane mode lands with its own recipe.** `coding-loop/FR-127` merges
  a passing hand-back into the local base; the runner archives in a
  commit of its own, writes one merge commit, the verdict record and a
  review note (`coding-loop/FR-020`, `FR-032`, `FR-043`). Switching
  from lanes to the loop would change what a reviewer reads.
- **No skill has an eval.** The repository's skills guide records it as
  known debt: their triggering and their effect are untested.

The orchestrator's answer: the recommended practice is a thin prompt
per role and all know-how in versioned skills, so one text serves the
local and the remote loop, Claude Code and Cursor, and can be
evaluated. The planner and the coder keep the product's skills (the
owner's decision recorded in `run-a-change-through-a-coding-loop`: no
prompt assembled in Lagrange code). Lagrange ships the rest.

## What Changes

- **`lagrange-reviewer`** (`coding-loop/FR-146`): reviews a hand-back
  or a finished change. Deterministic steps first (committed work, the
  trial merge and gates through `mix gatehouse.handback`, the verdict
  record, protected paths, ticked tasks with their verify and
  fault-injection lines, the named-app check), then the judgement
  against the specs, then one verdict: land, send back, or escalate to
  the person. The loop's read-only reviewer runs it too.
- **`lagrange-lane-protocol`** (`coding-loop/FR-147`): the rules every
  lane and loop session follows, and the hand-back format.
- **Lane mode writes the loop's records** (`coding-loop/FR-145`).
  `mix gatehouse.openspec.task_commit` writes the one task commit shape
  the runner also writes; a lane-mode landing follows the runner's
  landing step by step and writes the same archive commit, merge
  commit, verdict record and review note, marked `driver: lane`. Once
  the loop's package loads in the product, approved changes run
  through the local loop, not lanes. SCR-001 on
  `ship-the-orchestrator-skill` proposes the matching text for
  `coding-loop/FR-127`.
- **Every name a Lagrange skill uses exists** (`verification/FR-1060`):
  mix tasks, loop tools, skills and reference files, the check of
  `coding-loop/FR-121` widened to every `lagrange-*` skill.
- **Every Lagrange skill ships an eval set** (`verification/FR-1061`):
  a few graded prompts under `evals/`, run on the live tier.

## Non-Goals

- Editing the product's own skills (`openspec-propose`,
  `openspec-apply-change` and the rest): they are the product's.
- An agent protocol of Lagrange's own: skills are plain `SKILL.md`
  files with `references/`, loaded the way each agent tool loads them.
- Building the loop's runner; `run-the-loop-the-same-on-every-host`
  makes the runner call the same task commit and skills.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-145` to `coding-loop/FR-147`.
- `verification`: adds `verification/FR-1060` and `verification/FR-1061`.

## Impact

- `packages/gatehouse_openspec` (app `gatehouse_openspec`):
  `priv/claude_plugin/skills/lagrange-reviewer/` and
  `priv/claude_plugin/skills/lagrange-lane-protocol/`, each with
  `references/` and `evals/evals.json`; `evals/evals.json` for
  `lagrange-orchestrator`; `mix gatehouse.openspec.task_commit` and its
  module; `test/claude_plugin_test.exs`, `test/task_commit_test.exs`;
  `CHANGELOG.md`.
- `ops` (app `lagrange_ops`): `test/skill_names_test.exs`,
  `test/lane_mode_parity_test.exs`, `test/reviewer_skill_live_test.exs`,
  `test/lane_protocol_live_test.exs`, `test/skill_evals_live_test.exs`,
  and scenarios added to `test/orchestrator_skill_live_test.exs`.
- The orchestrator skill's lane playbook points at the two skills
  instead of restating them (edits listed in tasks 4.1 and 4.2).

## Consumers

- Lagrange's orchestrator sessions and their lanes, briefed by hand
  today. Cost: two skills to keep. Escape hatch: a brief may still
  state a rule in full; the skills only remove the need.
- A product's loop through `run-the-loop-the-same-on-every-host`.
  Cost: none past installing the plugin it already installs.

## Evidence

- The owner's question of 2026-11-05, quoted under Why.
- The lane playbook of the `lagrange-orchestrator` skill
  (`references/lanes.md`, "Start lanes" and "Review a hand-back").
- The "Known debt" line of the repository's skills guide: the skills
  have no evals.
- `coding-loop/FR-127` against `coding-loop/FR-020`, `FR-032` and
  `FR-043`: two landing recipes for one base.
