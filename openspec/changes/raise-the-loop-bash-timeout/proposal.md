## Why

MEASURED 2026-11-15 on loop host dev1, 265 loop sessions (4515 tool calls): 315 background commands were stopped after reaching their background time limit. The harness backgrounds a long command and kills it when its Bash `timeout` runs out (default 120000 ms), mostly `mix test` and `mix precommit` started without a timeout and then rerun. The measurement is recorded in `docs/agents/measurements.md`.

The measurement is recorded at `docs/agents/measurements.md:138`.

## What Changes

- The loop's settings layer sets `BASH_DEFAULT_TIMEOUT_MS=600000` and `BASH_MAX_TIMEOUT_MS=3600000` in the settings `env`, so a gate is no longer killed at 2 minutes. The `PostToolUse` hook stays.
- The coder's system prompt gains one sentence: batch independent tool calls in one message and wait for a backgrounded job's completion notice rather than polling.
- The `lagrange-lane-protocol` skill replaces its conflicting wait rules with one set (no spec text).

## Non-Goals

- Changing the soft or hard limit, or how the hook delivers the stable-point message.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-053` gains scenario S8 (the settings layer's Bash timeouts).

## Impact

- lagrange_loop: `Lagrange.Loop.Prompt.settings/0` and `system/0`.
- gatehouse_openspec: the plugin's `lagrange-lane-protocol` skill.
