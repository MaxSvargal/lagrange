## Why

A coder's raw stream is mostly tool output, so a person or an agent
looking for why a task stalled reads pages to find the failing call.
`pawl`'s report across runs said whether unattended work pays; the loop
records every turn's usage (`coding-loop/FR-022`) but prints no total.
This change comes last: it reads what the other loop drafts record, the
reviewer's rounds and archives (`review-and-land-a-finished-change`), and
serves its digest through the chat's MCP server
(`drive-a-loop-from-a-chat-within-limits`).

## What Changes

- **A session is read as a digest.** `mix lagrange.loop transcript RUN`
  prints each turn's tool calls by name, failures, denials, files, verdict
  and tokens; `--task`, `--full` and `--search` narrow or widen it, and
  the MCP server serves the same digest.
- **A report across runs.** `mix lagrange.loop report` prints converged
  and parked tasks, repairs, reviewer rounds, denials, tokens and cost per
  converged task, and archived changes for a period.

## Non-Goals

- A second log. The digest is built from the engine's raw capture and
  the harness's own session files.
- A web page of runs.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-023` and `coding-loop/FR-024`.

## Impact

- `packages/lagrange_loop`: `capture_raw_stream?` on its runs,
  `transcript`, `report` and the digest's MCP tool.

## Consumers

- RESHER: its owner reads why a task parked without opening session logs.
  Cost: the engine's raw capture on disk for seven days.
- axonn, Reelsberry. Cost: none until they adopt the package.
