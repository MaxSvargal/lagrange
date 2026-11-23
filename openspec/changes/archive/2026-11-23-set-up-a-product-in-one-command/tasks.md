## 1. The toolchain

- [x] 1.1 Pin `jq` in the framework's `mise.toml` (`platform/FR-335`).
  Fault-injection: mise.toml -- the jq pin removed
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_gen_mise_toml_test.exs:19 -- "pins every tool at the resolved Lagrange's pin and runs mise install before mix setup"
- [x] 1.2 `mix lagrange_gen.install` and `mix lagrange_gen.new` write the product's `mise.toml` from the resolved Lagrange's pins, with the `setup` task; `mix lagrange.upgrade` moves the pins and keeps the product's own tools (`platform/FR-335`).
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/mise_toml.ex -- merge drops the product's own tools
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_gen_mise_toml_test.exs:40 -- "moves the framework's pins and keeps the product's own tool"

## 2. The loop's own Postgres

- [x] 2.1 Ship `packages/lagrange_loop/priv/compose.yaml`; one function resolves the loop's database for every command, in D3's order (`coding-loop/FR-758`).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/database.ex -- the existing-database branch disabled
  Caught-by: packages/lagrange_loop/test/lagrange/loop/own_database_test.exs:62 -- "keeps that database, starts no compose project and names it once"
- [x] 2.2 `mix lagrange.loop setup` starts the loop's Postgres when D3 picks it, waits for it, then creates and migrates the database (`coding-loop/FR-758`).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/database.ex -- `--wait` changed to `--waitx`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/own_database_test.exs:25 -- "resolves to the loop's own Postgres, and setup starts its compose project"

## 3. One setup

- [x] 3.1 `mix setup` runs D4's steps, each checked before it acts, and reports every gap with its fix (`platform/FR-336`).
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange.setup.ex -- the Docker install hint removed
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_gen_setup_test.exs:47 -- "names Docker on the compose and loop steps, runs the rest, and exits non-zero"
- [x] 3.2 The harness step installs the plugin for Claude Code at local scope and the skills and MCP entry for Codex, for each harness on `PATH` (`coding-loop/FR-759`).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/setup_harnesses.ex -- exclude_local_settings dropped
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/setup_harnesses_test.exs:42 -- "gets the plugin at local scope, and git sees no change"

## 4. The guide

- [x] 4.1 `packages/gatehouse_openspec/guides/orchestrator.md` starts from `mise run setup`, and the agent sign-in moves to the loop's step as optional (`platform/FR-336`).
  {no-behavior: an operator guide, no code path}
