## Why

`mix gatehouse.openspec.skills --agents claude` installs every skill
under `priv/claude_plugin/skills/` (`lagrange-lane-protocol`,
`lagrange-orchestrator`, `lagrange-reviewer`) and records each file in
`.gatehouse/skills.json`. A product has no way to say which of them its
sessions need:

- **The hand step drifts.** RESHER's `docs/agents/loop.md` tells a
  person to delete the `lagrange-orchestrator` and `lagrange-reviewer`
  folders and their `skills.json` rows after each install, to keep the
  skill-description budget of its loop sessions. A person's commit
  re-added those rows without the files. `--check` cannot tell an
  intended omission from a missing file, so it reports both as
  `missing` or reports nothing useful.
- **The operator's skills have no home.** The owner, 2026-11-13: an
  operator must be able to run `lagrange-orchestrator` and
  `lagrange-reviewer` locally from the product's checkout in any agent
  harness, while loop sessions keep only what the product declares.
  Today the only choices are "tracked for everyone" or "deleted by hand".
- **The loop's MCP entry is tracked.** The install writes
  `lagrange-loop` into the tracked `.mcp.json`, so every clone, loop
  worktrees included, gets a server only the operator's chat uses; the
  lane protocol says a lane never calls the loop's tools.
- **Two harnesses only.** OpenAI Codex CLI and every client of the
  shared `.agents/skills/` convention read the same `SKILL.md` format
  and get no copy.

## What Changes

- **A product declares its loop skills** (`coding-loop/FR-380`):
  `skills: [only: ["lagrange-lane-protocol"]]` in `.gatehouse.exs`.
  Absent, every shipped skill is declared, as today. An install writes
  only the declared skills and removes a previously recorded file that
  is no longer wanted, only when it still matches its record. `--check`
  never names an undeclared skill as missing and names each recorded
  row that is no longer wanted as `stale`. An unknown name is refused
  before anything is written.
- **An operator role installs local-only files** (`coding-loop/FR-383`):
  `mix gatehouse.openspec.skills --role operator --agents LIST` writes
  the shipped skills the product does not declare, and the
  `lagrange-loop` MCP entry, into the same checkout; records them in the
  untracked `.gatehouse/skills.local.json`; and lists every path it
  owns in a marked block of `.git/info/exclude`, never in `.gitignore`.
  A target git tracks is left and reported. `--check` and `--uninstall`
  work on the operator's files the same way.
- **The MCP entry is the operator's** (`coding-loop/FR-131`, modified):
  only `--role operator` writes `lagrange-loop`. A loop-role install
  removes the entry it recorded earlier, and a JSON file left with no
  server and no other key.
- **Codex and the shared folder** (`coding-loop/FR-128`, modified):
  agents `codex` (skills in `.agents/skills/`, MCP in
  `.codex/config.toml`) and `agents` (skills in `.agents/skills/`, no
  MCP). One copy per folder; Cursor gets no copy of its own when another
  agent in the run writes a folder it reads.

## Non-Goals

- Editing `~/.claude.json` for Claude Code's local MCP scope: a file
  Claude Code rewrites while it runs. When `.mcp.json` is tracked, the
  operator install reports it and the person decides.
- A TOML library: the Codex entry is a whole `.codex/config.toml` the
  install owns; a person's own file is foreign and left.
- Harnesses whose skill folders were not checked against their docs in
  this change (Gemini CLI, Windsurf and others): a harness that scans
  `.agents/skills/` is served by `agents`.
- A separate operator declaration: the operator gets every shipped skill
  the product does not declare.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: modifies `coding-loop/FR-128` and `coding-loop/FR-131`;
  adds `coding-loop/FR-380` and `coding-loop/FR-383`.

## Impact

- `packages/gatehouse_openspec` (app `gatehouse_openspec`):
  `Gatehouse.OpenSpec.SkillsInstall`, `mix gatehouse.openspec.skills`,
  `test/skills_install_test.exs`, `README.md`, `CHANGELOG.md`, and the
  install line of the `lagrange-orchestrator` skill.
- `packages/gatehouse` (app `gatehouse`): `:skills` joins the known keys
  of `Gatehouse.Config`.

## Consumers

- RESHER (`docs/agents/loop.md`, `.gatehouse/skills.json`): declares
  `skills: [only: ["lagrange-lane-protocol"]]` in `.gatehouse.exs`; one
  install drops the hand-added rows and the tracked `lagrange-loop`
  entry; the operator runs `--role operator` in the checkout.
  Cost: one key, two commands, one commit.
  Escape hatch: without the key nothing changes but the MCP entry.
- Axonn, Reelsberry: their next loop-role install removes the tracked
  `lagrange-loop` entry.
  Cost: the operator runs `--role operator` once per checkout.
  Escape hatch: `claude mcp add` by hand, as at user scope.

## Evidence

- RESHER `docs/agents/loop.md`, the "role skills" row: the hand
  deletion after each install.
- RESHER `.gatehouse/skills.json` at 2026-11-13 holds rows only for
  `lagrange-lane-protocol` and `.mcp.json#lagrange-loop`, after a
  person's commit that had re-added the deleted skills' rows.
- The owner's scope of 2026-11-13, quoted under Why.
