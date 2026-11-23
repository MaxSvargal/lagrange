## 1. The toolchain

- [ ] 1.1 Pin `jq` in the framework's `mise.toml` (`platform/FR-335`).
- [ ] 1.2 `mix lagrange_gen.install` and `mix lagrange_gen.new` write the product's `mise.toml` from the resolved Lagrange's pins, with the `setup` task; `mix lagrange.upgrade` moves the pins and keeps the product's own tools (`platform/FR-335`).

## 2. The loop's own Postgres

- [ ] 2.1 Ship `packages/lagrange_loop/priv/compose.yaml`; one function resolves the loop's database for every command, in D3's order (`coding-loop/FR-758`).
- [ ] 2.2 `mix lagrange.loop setup` starts the loop's Postgres when D3 picks it, waits for it, then creates and migrates the database (`coding-loop/FR-758`).

## 3. One setup

- [ ] 3.1 `mix setup` runs D4's steps, each checked before it acts, and reports every gap with its fix (`platform/FR-336`).
- [ ] 3.2 The harness step installs the plugin for Claude Code at local scope and the skills and MCP entry for Codex, for each harness on `PATH` (`coding-loop/FR-759`).

## 4. The guide

- [ ] 4.1 `packages/gatehouse_openspec/guides/orchestrator.md` starts from `mise run setup`, and the agent sign-in moves to the loop's step as optional (`platform/FR-336`).
