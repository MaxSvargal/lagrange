## Why

`Lagrange.Loop.Agent.CLI.args/2` starts every coder and reviewer session
with `--permission-mode bypassPermissions` and no MCP isolation, so the
session loads every server in the repository's `.mcp.json`. The
`lagrange-loop` entry that `gatehouse.openspec.skills` writes there would
let a bypass-permission coder drive its own loop (answer, resume,
approve), which `drive-a-loop-from-a-chat-within-limits` forbids ("a
coder's session never reaches it"). Today the entry also makes every
session start spend a `mix` compile on it.

## What Changes

- Every turn's argv carries `--strict-mcp-config` with no `--mcp-config`,
  so a session loads no MCP server.
- A test asserts the flag in the argv.

## Non-Goals

- Giving a session a chosen MCP server; no stage declares one yet.
- Other flags of the turn's argv.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Agent.CLI.args/2` and `cli_tier_test.exs`.
