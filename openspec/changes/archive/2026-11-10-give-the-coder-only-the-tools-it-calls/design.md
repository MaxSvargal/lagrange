## Context

`Agent.Cli.args/2` adds `--tools` when the request map has a `tools:` key.
`Reviewer` sets it; `Runner`'s coder request does not. `RolePrompt` holds a
per-role `Tools:` text for the prompt.

## Decisions

### D1. One list per role in `RolePrompt`

`RolePrompt.tools/1` returns the CLI list of a role, or nil for the planner,
which keeps every tool. The prompt's `Tools:` line is that list with spaces.
The list is the recorded calls (Read, Edit, Bash) plus what the prompt and
lane protocol name: Write, Grep, Glob, Skill, Monitor, TaskStop.

## Reuse record

- `Agent.Cli.args/2` already maps a request's `tools:` to `--tools`.
- `Lagrange.Loop.Test.ScriptedAgent.requests/1` gives the coder request.

## Enforcement

`coding-loop/FR-247` in
`packages/lagrange_loop/test/lagrange/loop/coder_tools_test.exs`.
