## Why

A coder turn starts with about 30800 tokens of context (MEASURED
2026-11-09). About 6800 of them are the schemas of tools no coder of the
recorded loop sessions called: Agent, Workflow, ScheduleWakeup,
ReportFindings, ListAgents and advisor. The reviewer request already passes
an allow-list (`--tools "Read,Grep,Glob"`); the coder request passes none, so
the CLI loads every tool. Recorded coder turns call Read, Edit, Bash and the
closing note's StructuredOutput; the role prompt names the product's skill
(`/openspec-apply-change`), which needs `Skill`, and the lane protocol tells
a coder to wait with `Monitor` and stop jobs with `TaskStop`.

## What Changes

- `coding-loop/FR-247`: the coder request carries a `--tools` list of
  Read, Edit, Write, Bash, Grep, Glob, Skill, Monitor and TaskStop. The list
  and the role prompt's `Tools:` line come from one place,
  `Lagrange.Loop.RolePrompt.tools/1`, which the reviewer request reads too.

## Non-Goals

- The loop config `tools:` key (executables on PATH) is untouched.
- The planner request keeps every tool.
- Subagent control by role (`coding-loop/FR-227`) stays in
  `keep-loop-agents-silent-until-the-handoff`; this list has no subagent tool.

## Risks and decided questions

- Risk: a coder needs a tool outside the list (a web fetch, a todo list).
  The turn then reports it cannot call it and the coder falls back to Bash
  or Read. Add the tool to `RolePrompt` when a recorded turn shows the need.
- `--tools` limits built-in tools only; the `--json-schema` closing note's
  StructuredOutput stays available, as for the reviewer.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-247`.

## Impact

- `packages/lagrange_loop`: `RolePrompt.tools/1`, `Runner` (coder request),
  `Reviewer` (reads its list from `RolePrompt`).
