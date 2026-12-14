## Why

Owner, 2026-12-09 (translated), on haiku for gathering and summarising: "do loop agents really use it?"; on the session prefix: "how to optimise it?"; and agreement to a haiku scout and a shared prefix.

They do not. The coder's tool list is `Read,Edit,Write,Bash,Grep,Glob,Skill,TaskStop` (`packages/lagrange_loop/lib/lagrange/loop/role_prompt.ex:33-37`), with no `Agent`, so a coder cannot start a subagent and every search and read is paid at the coder's model on a context that grows with it. The first call of each coder session writes about 14.5 k tokens to the cache while later calls read 96% (217 transcripts, 2026-12-08): what differs between sessions sits before the conversation. The agent CLI documents what varies there: the working directory, the auto-memory path, the git snapshot (code.claude.com docs, prompt caching and env vars pages, read 2026-12-09). The coder runs on the default system prompt with `--append-system-prompt` (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:372-385`), so all three apply. Bash output reaches the context up to the CLI's default 30 000 characters per call.

## What Changes

- **`coding-loop/FR-2160`: a coder may start one subagent, the scout, on a cheap model.** The coder's tools gain `Agent`; the runner passes a `scout` agent (`--agents`) with tools `Read,Grep,Glob` and the model `loop: [models: [scout:]]`, default `"haiku"`, denies the built-in agent types, and sets the CLI's subagent model to the scout's so no subagent runs on the coder's model. The coder's prompt says to send the scout any question that needs more than three files read and to take back file:line answers.
- **`coding-loop/FR-2161`: the scout's tokens count.** The `turn` event records the subagent calls and their tokens apart from the coder's, from the stream's events tagged with a parent tool use, and `metrics --tokens` (`coding-loop/FR-2107`) shows them under role `scout`.
- **`coding-loop/FR-2162`: sessions share the prefix.** The coder's argv adds `--exclude-dynamic-system-prompt-sections`, and its settings set `CLAUDE_CODE_DISABLE_GIT_INSTRUCTIONS=1`, `CLAUDE_CODE_PROMPT_CACHE_TTL=1h` and `BASH_MAX_OUTPUT_LENGTH` from `loop: [bash_output_chars:]`, default `15000`. Lagrange's own `loop: [session_tokens:]` returns from `400_000` to the platform's `220_000`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2160` to `coding-loop/FR-2162` (added).

## Non-Goals

- A scout for the reviewer or planner. The reviewer reads what it judges; a cheap summary between it and the diff is the failure review exists to stop.
- A scout that edits. It has no `Edit`, `Write` or `Bash`.
- A custom system prompt. `--system-prompt` drops the CLI's tool guidance (docs); appending keeps it.
- A file-and-line pre-brief: `coding-loop/FR-1872` (`packages/lagrange_loop/lib/lagrange/loop/pack.ex`) already puts it in the first message.
- One working directory shared by every seat. The directory the CLI announces is the task's worktree; whether a fixed per-seat path pays is decided from `coding-loop/FR-2109`'s prefix breaks after this change.

## Metric

- `scout_share_and_first_call_write` (`metrics --tokens`). Baseline: 0 subagent calls in loop turns; the first call of a session writes about 14.5 k tokens; one-hour cache writes are already 100% of writes on 217. Target: scout calls above 10% of a coder turn's calls, weighted tokens per closed task down against 2026-12-09, first-call write below 10 k. Guards: coder first-pass share within 5 points, scout below 15% of a turn's weighted tokens, TTL back to five minutes if first-call read does not rise within a week. Details in design.md, Observability.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/role_prompt.ex`, `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex`, `packages/lagrange_loop/lib/lagrange/loop/prompt.ex` (settings env and the scout line), `packages/lagrange_loop/lib/lagrange/loop/config.ex` (`scout`, `bash_output_chars`), `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex`, `packages/lagrange_loop/lib/lagrange/loop/tokens.ex`, `.gatehouse.exs`.
