## Why

The orchestrator skill reaches a person's chat only through the
gatehouse-openspec plugin, and only in Claude Code. The owner asked on
2026-11-05 for the Lagrange skills in both Claude Code and Cursor, from
one command. Today a Cursor user copies `SKILL.md` folders by hand, a
copy drifts from the shipped skill without anyone noticing, and nothing
registers the loop's MCP server for either agent.

## What Changes

- **One command installs the shipped skills for each agent.** `mix
  gatehouse.openspec.skills --agents claude,cursor [--scope
  project|user]` copies every skill under
  `priv/claude_plugin/skills/` into the folder each agent reads:
  `.claude/skills/` for Claude Code, `.cursor/skills/` for Cursor, under
  the project or the home directory. Cursor also reads `.claude/skills/`,
  so with both agents in one scope it gets no second copy.
- **It records what it wrote and never overwrites anything else.** Each
  written file's path and SHA-256 go into `.gatehouse/skills.json` under
  the scope's root. A file it did not write, or one edited since, is
  reported and left. A rerun writes only what changed in the source.
- **`--check` reports drift, `--uninstall` removes its own files.**
  Missing, outdated, edited and foreign files are named; the check
  writes nothing and fails on any of them.
- **It registers the loop's MCP server when the loop exists.** At
  project scope, when `Mix.Tasks.Lagrange.Loop` loads, it adds the
  `lagrange-loop` entry to `.mcp.json` (Claude Code) and
  `.cursor/mcp.json` (Cursor), touching no other key, under the same
  record.

## Non-Goals

- Replacing the plugin. The marketplace install stays the Claude Code
  path for hooks; this command serves skills and the MCP entry, and
  Cursor, which has no plugin format for these hooks.
- Cursor rules (`.cursor/rules/*.mdc`). Cursor reads Agent Skills
  directly; a rule copy would be a second source.
- Symlinks. A symlink into `deps/` breaks when deps move or are
  cleaned, and Cursor's documentation does not say it follows them.
- Writing `~/.claude.json` or user-scope MCP entries. A loop server is
  per project; at user scope the command prints the `claude mcp add`
  line instead.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-128` to `coding-loop/FR-131`, installing
  the shipped skills and the loop's MCP entry for Claude Code and Cursor.

## Impact

- `packages/gatehouse_openspec` (app `gatehouse_openspec`):
  `lib/mix/tasks/gatehouse.openspec.skills.ex`,
  `lib/gatehouse/open_spec/skills_install.ex`,
  `test/skills_install_test.exs`, `README.md`, `CHANGELOG.md`.
- The orchestrator skill's `SKILL.md`: one line on installing it into
  Cursor.

## Consumers

- A person who drives the loop from Cursor.
- A Claude Code user who wants the skills in a project without the
  marketplace.

## Evidence

- The owner's request of 2026-11-05, relayed by the orchestrator.
- MEASURED 2026-11-05 in `design.md`: where each agent reads skills and
  MCP servers, from their documentation.
