## Context

A coder turn is one `claude -p` call with the default system prompt plus the loop's appended prompt (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:372-385`), the tool list of `packages/lagrange_loop/lib/lagrange/loop/role_prompt.ex:33-37` and settings with two hooks and two Bash variables (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:126-160`). A session carries up to `batch_tasks` tasks of one change; `coding-loop/FR-1872` puts the task's files and lines in the first message.

## Evidence

- 217 coder transcripts, 2026-12-08 (orchestrator): in-session cache read 96%; the first call of a session writes about 14.5 k tokens; 0 `Agent` tool uses (the tool is not offered).
- Agent CLI docs read 2026-12-09 (prompt caching, CLI reference, env vars, sub-agents): the working directory, platform and auto-memory path sit before the conversation and make sessions in different directories miss each other's cache; `--exclude-dynamic-system-prompt-sections` moves the per-user part to the first user message and applies to the default prompt only; `CLAUDE_CODE_DISABLE_GIT_INSTRUCTIONS=1` drops the git snapshot; `CLAUDE_CODE_PROMPT_CACHE_TTL=1h` forces the one-hour TTL; `BASH_MAX_OUTPUT_LENGTH` defaults to 30 000 characters; a subagent's model resolves from its definition, then `CLAUDE_CODE_SUBAGENT_MODEL`, then the parent; stream events of a subagent carry `parent_tool_use_id`; whether `result.usage` includes subagent tokens is not documented.
- Lagrange `.gatehouse.exs`: `loop: [session_tokens: 400_000]`; the platform default is `220_000` (`packages/lagrange_loop/lib/lagrange/loop/config.ex`). Cache read is priced per token per call, so the larger budget lets each late call re-read up to 400 k.

## Goals / Non-Goals

Goals: cheap reads move off the coder's model; the scout's cost is visible; less of each session's first call is written fresh. Non-goals: proposal.md.

## Decisions

- **The harness's own subagent, not a loop tool.** The CLI already runs a subagent with its own context and model and returns only its answer; a loop-built tool would reimplement that and its streaming. The loop only narrows it: one agent, read-only, cheap model, built-ins denied, and the subagent model variable as a second lock.
- **Measure the stream before trusting totals.** Task 1.1 records a real stream with a scout call so `FR-2161` reads documented fields, not guessed ones.
- **15 000 characters of Bash output.** Half the CLI default; a red test run's useful part is its tail, and `mix` gate output is already short. A product raises it in one line.
- **No fixed working directory yet.** `FR-2109` of `measure-token-use-cache-reuse-and-limit-windows` counts prefix breaks; with the git snapshot and memory path out, the directory is what remains, and its share is measured before seats change paths.

## Risks / Trade-offs

- [The scout's summary misleads the coder] -> it answers with file:line; the coder reads the lines it edits; edits and gates stay the coder's.
- [Built-in agent names change in a CLI release] -> the subagent model variable still forces any subagent onto the scout's model.
- [A capped Bash output hides the line that matters] -> the CLI keeps the head and tail; the gate's findings are also written to the task's red.

## Forward review

### Related changes

- `route-each-task-by-its-tier`: independent; it picks the turn's model, this cuts tokens inside the turn.
- `measure-token-use-cache-reuse-and-limit-windows`: `FR-2161` extends its `turn` record and report.
- `make-coder-sessions-cheap-and-quiet`: related; its quiet tools and round cap stay.

### Options

Two-way door: argv flags and settings; removing them restores today's turn.

### Load and time budget

No new process; the scout runs inside the coder's CLI.

### Complexity

O(stream events) per turn, as today.

### Resource bounds

Two `turn` fields for scout calls and tokens.

### Recursion and re-entry

The scout has no `Agent` tool, so it cannot start another.

### Failure and degraded mode

A CLI that rejects `--agents` or the flag fails the turn's start check; the operator sets `loop: [models: [scout: nil]]` to drop the scout and the flag.

### Security and tenancy

The scout reads only within the worktree the coder can read and holds no write tool.

### Public interface

`loop: [models: [scout:]]`, `loop: [bash_output_chars:]`, role `scout` in `metrics --tokens`.

### Observability

`metrics --tokens` rows for `scout`; first-call figures of `FR-2106`.

### Second and third step

After a week: compare first-call cache write and tokens per closed task with 2026-12-09; then decide the per-seat working directory.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/role_prompt.ex:33-37`,
`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:372-385`,
`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:126-160`.
