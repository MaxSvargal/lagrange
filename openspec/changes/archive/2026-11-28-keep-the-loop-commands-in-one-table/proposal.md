## Why

`mix lagrange.loop` keeps its 39 commands (38 listed, `deliver` hidden) in four hand-kept lists that already disagree:

- the usage lines of its moduledoc (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:7-71`), what a person reads in `mix help lagrange.loop`;
- the switches each command takes, `@takes` (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:285-325`), which refuses any other switch;
- the one-line usage an unknown command prints (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:554-557`);
- the MCP tools and their descriptions, `@tools` (`packages/lagrange_loop/lib/lagrange/loop/mcp.ex:22-70`), what an orchestrator agent reads.

The help names `watch [--once]` (`:17`) while `watch` takes `--base`, `--agent-cli`, `--once` and `--interval` (`:293`); `gc` takes `--base` (`:308`) and `metrics` `--policy` (`:301`), and no usage line names either. The `deploy` tool says `--staging` only (`packages/lagrange_loop/lib/lagrange/loop/mcp.ex:39`) while `deploy` takes `--base` and `--by` (`:303`). `switches_test` asserts `inbox takes no switch` (`packages/lagrange_loop/test/lagrange/loop/switches_test.exs:48`), but `inbox` took `--for` and `--wait` (`:300`) and nothing updated the test, so the loop suite is red today.

An unknown command reaches its usage only after the build lock and the host profile (`:361`, `:370`): a mistyped `mix lagrange.loop stauts` on a host whose profile does not load prints `the loop refused to start` instead of the commands.

## What Changes

- `Lagrange.Loop.Commands` holds one row per command: its name, its usage lines with their summaries, the switches it takes, and whether it is an MCP tool (`setup` and `mcp` are not) or hidden (`deliver`). The switch types move with it.
- The moduledoc's usage block, the unknown command's usage, the refusal of a switch a command does not take, and `Lagrange.Loop.Mcp`'s tool list and descriptions are each read from it.
- Each row's usage lines name every switch the row takes, so the help and the tools tell a person and an agent the whole command.
- An unknown command prints the usage before it takes the build lock or reads the host profile.
- `switches_test` reads `inbox`'s refusal as it is, and the no-switch case moves to `react`.

## Non-Goals

- The dispatch `case` over argument shapes stays hand-written: its guards (`--staging`, `--steward`, `--change`) choose among clauses of one command.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, which `finish-the-runner-split-and-hold-its-state-in-one-struct` owns, and the moduledoc's prose paragraphs.
- Splitting the 1,937-line task into one module per command.

## Impact

- `packages/lagrange_loop`: new `lib/lagrange/loop/commands.ex` and `test/lagrange/loop/commands_test.exs`; `lib/mix/tasks/lagrange.loop.ex`, `lib/lagrange/loop/mcp.ex`, `test/lagrange/loop/switches_test.exs`.
- The MCP tool descriptions change wording: each becomes the command's usage lines.

## Consumers

- RESHER: `config/config.exs` runs the loop; its orchestrator's MCP tools and `mix help lagrange.loop` name every switch a command takes, and a mistyped command prints the commands.
  Cost: none, no call change.
  Escape hatch: none needed.
- Axonn: `.gatehouse.exs` runs the loop, as above.
  Cost: none.
  Escape hatch: none needed.
