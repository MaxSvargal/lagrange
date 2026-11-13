## Context

`Gatehouse.OpenSpec.SkillsInstall` turns the run's agents into targets
(a skill file under an agent's skills folder, or an MCP entry), compares
each with `.gatehouse/skills.json` and writes, reports or removes. Its
rules (`coding-loop/FR-128` to `FR-131`): never overwrite a file it did
not write, record what it wrote by SHA-256, `--check` writes nothing,
`--uninstall` removes only unchanged own files.

## Harness paths, checked 2026-11-13

| Agent | Skills, project / user | MCP, project | Source |
|---|---|---|---|
| `claude` | `.claude/skills/` / `~/.claude/skills/` | `.mcp.json` | https://code.claude.com/docs/en/skills, https://code.claude.com/docs/en/mcp |
| `cursor` | `.cursor/skills/` / `~/.cursor/skills/`; also reads `.agents/skills/`, `.claude/skills/`, `.codex/skills/` | `.cursor/mcp.json` | https://cursor.com/docs/context/skills, https://cursor.com/docs/context/mcp |
| `codex` | `.agents/skills/` (from the working directory up to the repository root) / `~/.agents/skills/` | `.codex/config.toml`, read for trusted projects only | https://learn.chatgpt.com/docs/build-skills, https://learn.chatgpt.com/docs/extend/mcp?surface=cli |
| `agents` | `.agents/skills/` / `~/.agents/skills/` | none | https://agentskills.io/client-implementation/adding-skills-support.md |

Claude Code keeps local-scope MCP servers in `~/.claude.json` under the
project's path; only `.mcp.json` lives in the checkout. The Agent Skills
guide calls `.agents/skills/` the cross-client convention and defines no
MCP file.

## Decisions

### D1. The declaration lives in `.gatehouse.exs`, all by default

`skills: [only: [NAME, ...]]`. `SkillsInstall.declared/1` reads it from
the project at the working directory, for both scopes. Absent, every
shipped skill is declared, so a product that says nothing installs what
it installs today. A name that is not a shipped skill raises before
anything is written: a typo would otherwise install nothing and look
clean. `:skills` joins `Gatehouse.Config`'s known keys next to
`:skill_budget`, as `:sessions` does for this package.

### D2. Two roles, two records, one rule set

| Role | Skills | MCP entry | Record | Ignored by |
|---|---|---|---|---|
| `loop` (default) | declared | none | `.gatehouse/skills.json`, tracked | nothing |
| `operator` | shipped minus declared | `lagrange-loop` | `.gatehouse/skills.local.json` | a block in `.git/info/exclude` |

Every shipped skill belongs to exactly one role, so a checkout never
holds two copies. Loop worktrees and clean clones see only tracked files,
so they never load the operator's skills or its MCP server.

### D3. An install removes what is no longer wanted

Each record row under the run's agents' folders and MCP files that is
not a target of this run is stale. An install removes the file or entry
when it matches its row and drops the row; an edited one is reported and
kept; a row whose file is gone is dropped. `--check` names each stale row
and writes nothing. This heals RESHER's re-added rows in one run and
removes a loop-role `.mcp.json#lagrange-loop` from earlier installs. A
JSON MCP file left as `{"mcpServers": {}}` is deleted: it holds nothing.

### D4. The other role's record is a hand-off, not a stranger

A target that exists unrecorded but is recorded with the same SHA-256 in
the other role's record is adopted: recorded here, not reported foreign.
Removing a stale or uninstalled row that the other role's record also
holds drops the row and keeps the file. So a skill moved between roles
by editing `only:` survives either install order.

### D5. Local-only means excluded and untracked

The operator install resolves `git rev-parse --git-path info/exclude`
and keeps one block there between `# gatehouse.openspec.skills operator`
and `# end gatehouse.openspec.skills operator`: each skill folder, MCP
file and the local record, as `/path` lines, rebuilt from its record on
every install and removed with the last row. A target git tracks
(`git ls-files`) is left and reported `tracked`: excluding a tracked file
does nothing, and writing it would put local state in the next commit.
`--check` names a recorded path the block does not list as `unexcluded`.
Outside a git checkout (user scope) no block is written.

### D6. Codex's MCP entry is a whole file

Without a TOML parser the install cannot merge into a person's
`.codex/config.toml`. It writes the file whole when absent, three lines
under `[mcp_servers.lagrange-loop]`, and treats it as a file target: a
person's own file is foreign and left. Codex reads it only for trusted
projects; the install says so in its notes.

### D7. One copy per folder

Skill folders are collected per run and deduplicated: `codex` and
`agents` share `.agents/skills/`. `cursor` gets no folder of its own when
another agent in the run writes `.claude/skills/` or `.agents/skills/`,
both of which Cursor reads.

## Risks

- `.mcp.json` excluded locally hides a later tracked `.mcp.json` from
  `git add`. The block is marked and `--uninstall` removes it.
- A product whose loop sessions did use `lagrange-loop` loses it at the
  next loop-role install. None is known: the lane protocol forbids the
  loop's tools in a lane.
