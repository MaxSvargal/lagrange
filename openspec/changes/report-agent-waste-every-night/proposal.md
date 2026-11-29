## Why

Owner, 2026-11-28 (translated): "Can we help the platform's agents and raise their efficiency? More meta-programming? Make an optimistic 12-hour plan and stick to it." The orchestrator then read the coder transcripts by hand and found sessions of 185 to 207 rounds, `tasks.md` read again and again, a session that polled its own output files 52 times and one that printed 87k characters of `mix format`. Nothing in the platform reads those figures: `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:16` reads one turn's calls while it runs, and `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:718` (`--by-change`) sums turns per change, but no pass reads a finished session's transcript, so waste stays invisible until a person looks. Output a session reads back is context every later round pays for (`coding-loop/FR-022`). See design.md, Evidence.

## What Changes

- **A nightly pass reduces each coder session's transcript to figures (`coding-loop/FR-1667`).** For every transcript of the loop accounts changed in the last 24 hours it records one `waste` event of the loop store: rounds, peak context, price-weighted tokens, rounds before the first edit, tool calls and output bytes by command class, polls of files the session itself wrote and repeated reads of one file, with the change and task of the session's task run. It keeps counts and command classes only, never a prompt, a command line or an output. `mix lagrange.loop metrics --waste` prints the 10 sessions that cost most.
- **A session past a bound is a health alert (`coding-loop/FR-1668`).** The health pass finds `waste:SESSION` for a session of the last day past a bound (rounds, peak context, polls, repeated reads, bytes of one class), and `waste-draft:NAME` for each draft the pass wrote this week.
- **A class that grows week over week opens or extends a draft change (`coding-loop/FR-1669`).** When one command class's output bytes per session grew by half and more between two weeks, the pass opens the draft `cut-agent-waste-in-CLASS` with the figures as Evidence, or adds one Evidence line to the draft it opened before; once per class and ISO week.
- **The loop_host role installs the timer (`deployment/FR-1671`).** A daily service and timer run the pass as the steward over the loop accounts' Claude project directories, with a read grant of those directories for the steward; no hand install.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1667`, `coding-loop/FR-1668`, `coding-loop/FR-1669` (added); the pass extends the health pass `coding-loop/FR-1616`.
- `deployment`: `deployment/FR-1671` (added).

## Non-Goals

- Making sessions quieter, capping rounds or pricing a session's spend: the lanes lgagenttools-1128 (quiet tools, round cap, price-weighted spend) and lgautonomy-1128 (steward rules) build those; this change reads their effect.
- Reading prompts or tool outputs into the store: only counts and command classes are kept.
- Any change to `prompt.ex` or `runner.ex`.

## Metric

- Waste found by hand: 3 patterns found on 2026-11-28 by reading transcripts one by one. Target: every session past a bound is an alert item the morning after, and a class that doubled in a week has a draft with Evidence.

## Impact

- New `packages/lagrange_loop/lib/lagrange/loop/waste.ex` and `waste/session.ex`; `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex` (one check), `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` (`metrics --waste`), `packages/lagrange_loop/lib/lagrange/loop/mcp.ex` (the verb's help line).
- The loop_host role: `lagrange-waste` service and timer, a collector script, and defaults.
- New tests under `packages/lagrange_loop/test/lagrange/loop/` and `packages/lagrange_host/test/`.
