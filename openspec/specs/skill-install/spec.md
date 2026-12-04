# skill-install Specification

## Purpose
Installing the shipped skills and the loop's MCP entry for each agent, without overwriting what the command did not write.

## Requirements

### Requirement: `coding-loop/FR-128` - one command installs the shipped skills for Claude Code and Cursor

`mix gatehouse.openspec.skills --agents AGENTS` SHALL copy every skill
folder under the gatehouse-openspec package's `priv/claude_plugin/skills/`
that the run's role takes (`coding-loop/FR-380`, `coding-loop/FR-383`)
into each named agent's skill folder under the scope's root: the project
directory for `--scope project` (the default), the home directory for
`--scope user`. `claude` SHALL be served from `.claude/skills/<name>/`,
`cursor` from `.cursor/skills/<name>/`, and `codex` and `agents` from
`.agents/skills/<name>/`, one copy per folder; `cursor` SHALL get no
copy of its own when another agent of the run writes `.claude/skills/`
or `.agents/skills/`, because Cursor reads both. The command SHALL record
each file it writes, by path relative to the root and SHA-256 of what it
wrote, in its role's record under the root, and a second run with an
unchanged source SHALL write nothing. An unknown agent SHALL be refused
before anything is written.

#### Scenario: a fresh install for both agents {#coding-loop/FR-128/S1}
- **GIVEN** a project with no `.claude/skills/` or `.cursor/skills/`
- **WHEN** `mix gatehouse.openspec.skills --agents claude,cursor` runs
- **THEN** `.claude/skills/lagrange-orchestrator/SKILL.md` and its references equal the shipped files, `.cursor/skills/` does not exist, and `.gatehouse/skills.json` records every written file with its SHA-256

#### Scenario: Cursor alone {#coding-loop/FR-128/S2}
- **GIVEN** a project with no installed skills
- **WHEN** the command runs with `--agents cursor`
- **THEN** `.cursor/skills/lagrange-orchestrator/SKILL.md` equals the shipped file and `.claude/skills/` does not exist

#### Scenario: a rerun writes nothing {#coding-loop/FR-128/S3}
- **GIVEN** a project where the command ran and nothing changed since
- **WHEN** it runs again
- **THEN** it reports nothing written, and no installed file's modification time changed

#### Scenario: Codex and the shared folder get one copy {#coding-loop/FR-128/S4}
- **GIVEN** a project with no installed skills
- **WHEN** the command runs with `--agents claude,codex,agents,cursor`
- **THEN** `.claude/skills/lagrange-orchestrator/SKILL.md` and `.agents/skills/lagrange-orchestrator/SKILL.md` equal the shipped file, `.cursor/skills/` does not exist, and the record names each `.agents/skills/` file once

### Requirement: `coding-loop/FR-129` - the install never overwrites a file it did not write

Before writing a target file the command SHALL compare it with its
record. A target that exists and is not recorded SHALL be reported as
foreign and left. A recorded target whose content no longer matches the
recorded SHA-256 SHALL be reported as edited and left. A recorded target
that matches its record SHALL be replaced when the shipped file changed.
A report of a foreign or edited file SHALL name the file and SHALL make
the command exit non-zero after it has written every other file.

#### Scenario: a hand-edited installed file {#coding-loop/FR-129/S1}
- **GIVEN** an installed `SKILL.md` that a person edited afterwards, and a shipped `SKILL.md` that changed since the install
- **WHEN** the command runs
- **THEN** it reports the file as edited, the person's text is still there, and the command exits non-zero

#### Scenario: a file someone else put there {#coding-loop/FR-129/S2}
- **GIVEN** a project whose `.claude/skills/lagrange-orchestrator/SKILL.md` exists with no record
- **WHEN** the command runs with `--agents claude`
- **THEN** it reports the file as foreign and leaves its content unchanged

#### Scenario: a shipped update reaches an untouched copy {#coding-loop/FR-129/S3}
- **GIVEN** an installed copy nobody edited, and a shipped reference that changed since
- **WHEN** the command runs
- **THEN** the installed reference equals the new shipped file and the record holds its new SHA-256

### Requirement: `coding-loop/FR-130` - `--check` reports drift and `--uninstall` removes only the command's own files

`--check` SHALL write nothing and SHALL name each target that is missing,
outdated (recorded and unedited, but the shipped file changed), edited
or foreign, exiting non-zero when it names any. `--uninstall` SHALL
remove each recorded file that still matches its record and its record
entry, SHALL leave and report each edited one, SHALL remove a skill
folder it leaves empty, and SHALL remove the record when no entry is
left.

#### Scenario: a clean install checks clean {#coding-loop/FR-130/S1}
- **GIVEN** a fresh install
- **WHEN** `--check` runs
- **THEN** it names nothing and exits zero

#### Scenario: drift is named, not fixed {#coding-loop/FR-130/S2}
- **GIVEN** an install with one file deleted, one edited and the shipped skill changed in a third
- **WHEN** `--check` runs
- **THEN** it names the first as missing, the second as edited and the third as outdated, exits non-zero, and no file changed

#### Scenario: uninstall keeps an edited file {#coding-loop/FR-130/S3}
- **GIVEN** an install with one edited file
- **WHEN** `--uninstall` runs
- **THEN** every other installed file is gone, the edited file remains and is reported, and the record holds only its entry

### Requirement: `coding-loop/FR-131` - the install registers the loop's MCP server for each agent once the loop exists

At project scope, when `Mix.Tasks.Lagrange.Loop` loads in the project,
the command with `--role operator` SHALL set the `lagrange-loop` entry of
`mcpServers` to `{"command": "mix", "args": ["lagrange.loop", "mcp"]}`
in `.mcp.json` for `claude` and in `.cursor/mcp.json` for `cursor`,
creating the file when it is missing and keeping every other key, and
SHALL write `.codex/config.toml` holding a `[mcp_servers.lagrange-loop]`
table with the same command and arguments for `codex` when that file is
missing. It SHALL record each entry's SHA-256 under the same rules as a
file: an entry it did not write or that changed since is reported and
left. The loop role SHALL write no MCP entry. When the module does not
load it SHALL write no MCP entry and SHALL say the loop is not
installed. At user scope it SHALL write no MCP entry and SHALL print the
`claude mcp add` command for the person to run in a project.
`--uninstall` SHALL remove an entry that matches its record.

#### Scenario: both agents get the entry {#coding-loop/FR-131/S1}
- **GIVEN** a project whose `.mcp.json` holds another server, and a loadable loop module
- **WHEN** the command runs with `--role operator --agents claude,cursor`
- **THEN** `.mcp.json` holds the other server unchanged and the `lagrange-loop` entry, and `.cursor/mcp.json` holds the `lagrange-loop` entry

#### Scenario: no loop, no entry {#coding-loop/FR-131/S2}
- **GIVEN** a project where the loop module does not load
- **WHEN** the command runs with `--role operator`
- **THEN** no `.mcp.json` or `.cursor/mcp.json` exists and the output says the loop is not installed

#### Scenario: a person's own entry {#coding-loop/FR-131/S3}
- **GIVEN** a `.cursor/mcp.json` whose `lagrange-loop` entry a person wrote over SSH, with no record
- **WHEN** the command runs with `--role operator --agents cursor`
- **THEN** the entry is unchanged and reported as foreign

#### Scenario: the loop role removes the entry it recorded {#coding-loop/FR-131/S4}
- **GIVEN** a `.mcp.json` holding only the `lagrange-loop` entry, recorded in `.gatehouse/skills.json` by an earlier install, and a loadable loop module
- **WHEN** the command runs with `--agents claude`
- **THEN** `.mcp.json` does not exist and the record holds no `.mcp.json#lagrange-loop` row

#### Scenario: Codex gets its own config file {#coding-loop/FR-131/S5}
- **GIVEN** a project with no `.codex/` and a loadable loop module
- **WHEN** the command runs with `--role operator --agents codex`
- **THEN** `.codex/config.toml` holds `[mcp_servers.lagrange-loop]`, `command = "mix"` and `args = ["lagrange.loop", "mcp"]`, and a second run writes nothing

### Requirement: `coding-loop/FR-380` - a product declares which shipped skills its loop sessions get

The loop role SHALL install the shipped skills named under `skills:
[only:]` of the project's `.gatehouse.exs`, and every shipped skill when
the key is absent. A name that is not a shipped skill SHALL be refused
before anything is written. An install SHALL treat each row of its
record under the run's agents' folders and MCP files that is not a
target of the run as stale: it SHALL remove the file or entry when it
matches the row and drop the row, report an edited one and keep it, and
drop a row whose file is gone. `--check` SHALL name each stale row as
`stale`, SHALL NOT name a skill the product does not declare as
missing, and SHALL write nothing.

#### Scenario: only the declared skills are installed {#coding-loop/FR-380/S1}
- **GIVEN** a project whose `.gatehouse.exs` holds `skills: [only: ["lagrange-lane-protocol"]]`
- **WHEN** the command runs with `--agents claude`
- **THEN** `.claude/skills/` holds only `lagrange-lane-protocol`, every record row is under it, and `--check` names nothing and exits zero

#### Scenario: a skill no longer declared is removed {#coding-loop/FR-380/S2}
- **GIVEN** an install of every shipped skill, then `lagrange-reviewer`'s `SKILL.md` edited, `lagrange-orchestrator`'s folder deleted with its rows kept, and the declaration narrowed to `lagrange-lane-protocol`
- **WHEN** the command runs
- **THEN** the reviewer's unedited files are gone, its edited `SKILL.md` remains and is reported edited, no row names `lagrange-orchestrator`, and the command exits non-zero

#### Scenario: check tells a stale row from a missing file {#coding-loop/FR-380/S3}
- **GIVEN** the declaration of S1, an install, a deleted `lagrange-lane-protocol/SKILL.md`, and a row for `lagrange-orchestrator/SKILL.md` added to the record by hand
- **WHEN** `--check` runs
- **THEN** it names the lane protocol's `SKILL.md` as missing and the orchestrator's row as stale, and names no other `lagrange-orchestrator` or `lagrange-reviewer` file

#### Scenario: an unknown name is refused {#coding-loop/FR-380/S4}
- **GIVEN** a declaration naming `lagrange-lane-protocl`
- **WHEN** the command runs
- **THEN** it raises naming `lagrange-lane-protocl` and the shipped names, and writes nothing

### Requirement: `coding-loop/FR-383` - an operator installs the remaining skills as local-only files

`--role operator` SHALL install the shipped skills the product does not
declare and the MCP entries of `coding-loop/FR-131`, SHALL record them
in `.gatehouse/skills.local.json`, and in a git checkout SHALL keep a
marked block in the file `git rev-parse --git-path info/exclude` names
that lists each skill folder, MCP file and that record it owns, removing
the block with its last row. It SHALL NOT write `.gitignore`. A target
git tracks SHALL be left and reported as `tracked`. `--check` SHALL also
name each recorded path the block does not list as `unexcluded`. A target
that exists without a row but that the other role's record holds with
the same SHA-256 SHALL be adopted, not reported; removing a row the other
role's record also holds SHALL keep the file.

#### Scenario: the operator's files stay out of git {#coding-loop/FR-383/S1}
- **GIVEN** a git checkout with a loadable loop module, the declaration `skills: [only: ["lagrange-lane-protocol"]]` and a committed loop-role install
- **WHEN** the command runs with `--role operator --agents claude,codex`
- **THEN** `.claude/skills/lagrange-orchestrator/SKILL.md`, `.agents/skills/lagrange-reviewer/SKILL.md`, `.mcp.json` and `.codex/config.toml` exist, `.gatehouse/skills.local.json` records them, `.gatehouse/skills.json` is unchanged, `.gitignore` does not exist, and `git status --porcelain` prints nothing

#### Scenario: check and uninstall work on the operator's files {#coding-loop/FR-383/S2}
- **GIVEN** the install of S1, then one operator file edited and the exclude block's `.mcp.json` line deleted
- **WHEN** `--check` runs with the same role and agents, then `--uninstall`
- **THEN** check names the file as edited and `/.mcp.json` as unexcluded; uninstall keeps the edited file, removes every other operator file and the MCP entries, and leaves the loop-role files and `.gatehouse/skills.json` unchanged

#### Scenario: a tracked target is left {#coding-loop/FR-383/S3}
- **GIVEN** S1's checkout where `.mcp.json` is committed holding another server
- **WHEN** the command runs with `--role operator --agents claude`
- **THEN** `.mcp.json` is unchanged, it is reported as tracked, the skills are written, and the command exits non-zero

#### Scenario: a skill moves between roles {#coding-loop/FR-383/S4}
- **GIVEN** a loop-role install of every shipped skill, then the declaration narrowed to `lagrange-lane-protocol`
- **WHEN** the operator install runs, then the loop-role install
- **THEN** the operator install reports nothing for `lagrange-orchestrator` and records it locally, and after the loop-role install `.claude/skills/lagrange-orchestrator/SKILL.md` still exists and `.gatehouse/skills.json` has no row for it

### Requirement: `coding-loop/FR-759` - setup installs the orchestrator into each harness it finds

The harness step of `mix setup` SHALL, for each harness on `PATH`, install the orchestrator: for Claude Code, the `gatehouse` marketplace from `deps/lagrange` and the `gatehouse-openspec` plugin at local scope; for Codex, the operator role's skills and MCP entry. It SHALL write no tracked file, name each harness it skipped, and take the harnesses to install from `LAGRANGE_SETUP_HARNESSES` when set, `none` meaning no harness.

#### Scenario: Claude Code on PATH gets the plugin {#coding-loop/FR-759/S1}
- **GIVEN** a prepared checkout and `claude` on `PATH`, with no plugin installed
- **WHEN** the harness step runs
- **THEN** `claude plugin list` in the product shows `gatehouse-openspec` enabled, and `git status` shows no change

#### Scenario: none skips the harnesses {#coding-loop/FR-759/S2}
- **GIVEN** `LAGRANGE_SETUP_HARNESSES=none` and both `claude` and `codex` on `PATH`
- **WHEN** the harness step runs
- **THEN** it installs nothing and reports the step as skipped
