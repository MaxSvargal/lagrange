## 1. One command table

- [ ] 1.1 Make the stale case of `packages/lagrange_loop/test/lagrange/loop/switches_test.exs` read today's refusal: `inbox --json` is refused with `inbox takes --for TEXT, --wait N`, and the `takes no switch` assertion moves to `react --json`. Verify `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/switches_test.exs`. {no-behavior: a test assertion catches up with the switches `inbox` already takes} {tokens: 8000}
- [ ] 1.2 Write a test first in `packages/lagrange_loop/test/lagrange/loop/commands_test.exs`: for every command the moduledoc lists, the switches its usage lines name equal the switches its refusal of `--no-such-switch` says it takes. It is red on `watch`, `gc`, `metrics` and `run`, whose usage lines omit switches they take. Then add `Lagrange.Loop.Commands` with one row per command and the switch types, build the moduledoc's usage block, the unknown command's usage and the per-command refusal from it, and write each row's usage lines to name every switch it takes. Verify `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/commands_test.exs test/lagrange/loop/switches_test.exs test/lagrange/loop/mcp_server_test.exs`. {tokens: 60000}
  Fault-injection plan: drop `--base` from the `gc` row's usage line; the equality case fails naming `gc`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/commands_test.exs`.
- [ ] 1.3 Write a test first in `packages/lagrange_loop/test/lagrange/loop/commands_test.exs`: every tool `tools/list` returns describes each switch its command takes, and the tool names are the rows that are MCP tools. It is red on `deploy`, whose description names `--staging` alone. Then make `Lagrange.Loop.Mcp` read its tools and descriptions from `Lagrange.Loop.Commands` and delete `@tools`. Verify `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/commands_test.exs test/lagrange/loop/mcp_server_test.exs`. {tokens: 30000}
  Fault-injection plan: keep `@tools` in `mcp.ex`; the `deploy` case fails.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/commands_test.exs`.
- [ ] 1.4 Write a test first in `packages/lagrange_loop/test/lagrange/loop/switches_test.exs`: with `LAGRANGE_LOOP_HOST` naming a file that does not parse, `mix lagrange.loop stauts` raises the usage, starting `usage: mix lagrange.loop`. It is red because the host profile is read first and raises `the loop refused to start`. Then end an unknown command, one no row names, with the usage before the build lock and the host profile. Verify `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/switches_test.exs`. {tokens: 15000}
  Fault-injection plan: move the unknown-command check after `HostProfile.load!/1`; the case reads the profile error and fails.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/switches_test.exs`.

## 2. Gates

- [ ] 2.1 Run `mix gatehouse.openspec.task_commit keep-the-loop-commands-in-one-table --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
