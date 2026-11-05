## Context

The skills ship in `packages/gatehouse_openspec/priv/claude_plugin/skills/`
and reach Claude Code through the plugin's marketplace install
(`ship-the-orchestrator-skill`). The owner wants them in Cursor too, from
one command, with the loop's MCP server registered for both.

## What the agents read

MEASURED 2026-11-05 from the vendors' documentation:

- Claude Code loads skills from `~/.claude/skills/<name>/SKILL.md`
  (personal) and `.claude/skills/<name>/SKILL.md` (project, also from
  parent directories up to the repository root), and from plugins as
  `plugin:skill`. Personal wins over project on a name clash; plugin
  skills are namespaced and do not clash. A skill folder there may be a
  symlink. (https://code.claude.com/docs/en/skills)
- The plugin manifest's `skills` is "Path, or array of paths" and adds
  to the default `skills/` scan.
  (https://code.claude.com/docs/en/plugins-reference) The plugin loader
  agrees: MEASURED with Claude Code 2.1.280 in
  `ship-the-orchestrator-skill/design.md`.
- Claude Code reads project MCP servers from `.mcp.json` at the project
  root (`mcpServers`, each stdio entry `command`, `args`, `env`) and asks
  for approval in an interactive session before using one; user and
  local scope live in `~/.claude.json`, which `claude mcp add` manages.
  (https://code.claude.com/docs/en/mcp)
- Cursor loads Agent Skills from `.agents/skills/` and `.cursor/skills/`
  in the project and `~/.agents/skills/`, `~/.cursor/skills/` for the
  user, and for compatibility from `.claude/skills/`, `.codex/skills/`
  and their home counterparts. `SKILL.md` needs `name` and
  `description`; the name must match the parent folder. The page does
  not say whether symlinks are followed. (https://cursor.com/docs/skills)
- Cursor reads MCP servers from `.cursor/mcp.json` (project) and
  `~/.cursor/mcp.json` (user), shape `mcpServers` with `command`,
  `args`, `env`. (https://cursor.com/docs/context/mcp)

## Decisions

- **Copies, recorded, not symlinks.** The source stays one folder. A
  copy carries the SHA-256 of what was written, so a rerun can tell an
  untouched copy (update it) from an edited one (leave it). A symlink
  into `deps/` breaks on `mix deps.clean`, and Cursor's documentation is
  silent on symlinks.
- **One copy per folder an agent reads.** Cursor reads `.claude/skills/`,
  so with both agents in a scope only `.claude/skills/` is written; two
  copies would show Cursor each skill twice.
- **The record is `.gatehouse/skills.json` under the scope's root.** One
  file per scope lists every target the command owns: skill files and
  MCP entries (`.mcp.json#lagrange-loop`). The check, the update rule
  and the uninstall all read it; nothing else is trusted to say who
  wrote a file.
- **Exit status.** Any foreign or edited target makes the run exit
  non-zero after the rest is written, so a script sees it; the command
  never asks.
- **MCP only at project scope, only once the loop loads.** The loop
  server runs in one product's directory; a user-scope entry would start
  it in whatever directory the chat opened. Before the loop ships, an
  entry would point at a task that does not exist.
- **The name.** `mix gatehouse.install` is the Igniter installer of the
  `gatehouse` package, so this command is `mix gatehouse.openspec.skills`.

## Alternatives rejected

- Cursor rules (`.mdc`): a second format to keep in step, and Cursor
  reads `SKILL.md` already.
- Writing `.agents/skills/` for Cursor: Cursor would see both it and
  `.claude/skills/` when both agents are installed.
- Overwriting with a backup: the owner's rule is that a hand-edited file
  is reported, not clobbered.

## Reuse record

- The shipped skills folder and the plugin manifest of
  `ship-the-orchestrator-skill`.
- `JSON` from the standard library for `.mcp.json` and the record;
  `:crypto` for SHA-256.

## Enforcement

- FR-128 to FR-131: `test/skills_install_test.exs` in the package suite
  that `mix precommit` runs.

## Assumptions

- Cursor keeps reading `.claude/skills/`. If it stops, `--agents cursor`
  with `claude` must write `.cursor/skills/` too; the check would not
  notice, so the README names the documentation it relies on.

## Risks / Trade-offs

- A person who installs both the plugin and project skills sees the
  orchestrator twice in Claude Code (`gatehouse-openspec:lagrange-orchestrator`
  and `lagrange-orchestrator`). The README says to pick one.

## Open Questions

- Should the igniter installer `gatehouse_openspec.install` run this
  command for `claude` by default?
