## Why

Found 2026-12-19 in a product's orchestrator session (Claude Code desktop on a Mac, the loop on host 178 over ssh): each compaction left the session without its skill and rules, and the plugin's compaction trigger never fired. Measured causes:

1. The plugin gatehouse-openspec was installed only at project scope for the Lagrange checkout, so in the product's session no plugin hook ran: no SessionStart compaction context, no Stop hook for the inbox wait.
2. `orchestrator-handoff.sh` acts only when `.git/gatehouse/orchestrator-client-<session>` exists, which `brief --orchestrator` writes in the checkout where it runs (`packages/lagrange_loop/lib/lagrange/loop/client_handoff.ex:104`). The orchestrator runs `brief` on the loop host (ssh or remote MCP), so no client file is ever written on the client.
3. `handoff.on_compaction` defaults to false, and its text only says "run brief, then hand off". After a compaction the harness cuts the skill's text; nothing tells the session to reload `lagrange-orchestrator` and re-read its rules.
4. The product's `lagrange-loop` MCP entry runs `mix lagrange.loop mcp` locally, against a stale local store, though the loop lives on a host.

## Evidence

- `packages/gatehouse_openspec/priv/claude_plugin/scripts/orchestrator-handoff.sh:31` on base `6c7a5df7a4`: `[ -f "$client" ] || exit 0`, the client file written only by `Lagrange.Loop.ClientHandoff.register/3` (`packages/lagrange_loop/lib/lagrange/loop/client_handoff.ex`), which runs where `brief --orchestrator` runs.
- `packages/gatehouse_openspec/priv/claude_plugin/scripts/orchestrator-handoff.sh:79` on the same base: the compaction text is added only when `on_compaction` is true and only once per session.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/skills_install.ex:23` on the same base: the `lagrange-loop` entry is always `mix lagrange.loop mcp`.
- MEASURED 2026-12-19 in the product's orchestrator session on the Mac: no plugin hook ran after a compaction; the plugin was installed only at project scope for the Lagrange checkout (2026-11-08).

## What Changes

- **The client registers on its own side (`coding-loop/FR-10305`).** `orchestrator-handoff.sh` writes the session's client file on a `PostToolUse` of the Skill tool that loads `lagrange-orchestrator`, and on a `SessionStart` whose agent is the plugin's `lagrange-orchestrator`, wherever `brief` runs. The Stop hook's inbox wait (`coding-loop/FR-756`) then holds such a session too.
- **Every compaction re-orients a client (`coding-loop/FR-10306`).** With no setting, each `SessionStart` of source `compact` adds: reload the skill with the Skill tool, run `brief --orchestrator` through the host's MCP server or ssh before any other loop call, start the inbox wait, read the memory index's hard rules. `on_compaction: true` keeps its hand-off on top (`coding-loop/FR-198`, its hook sentence and S10 adjusted).
- **A product's operator install reaches the plugin and the host (`coding-loop/FR-10307`).** `mix gatehouse.openspec.skills --role operator` enables `gatehouse-openspec@gatehouse` in `.claude/settings.local.json` for Claude Code, and writes `lagrange-loop` as `ssh LOOP_OWNER@ADDRESS 'cd ~/loops/REPO && mix lagrange.loop mcp'` when the estate names a loop host for the checkout's repository (`Gatehouse.OpenSpec.SkillsInstall.loop_host/1`). The skill's `references/tools.md` says both.

## Non-Goals

- Installing the plugin's marketplace: the product's `.claude/settings.json`, written by `gatehouse.install`, already declares it.
- The Stop hook's inbox command stays `mix lagrange.loop inbox`; on a client with no local loop the re-orientation names the host's MCP or ssh.
- A loop checkout path other than the loop host role's default `~/loops/REPO`.

## Consumers

- RESHER: its orchestrator (Claude Code on a Mac, the loop on host 178) runs the plugin hook `packages/gatehouse_openspec/priv/claude_plugin/scripts/orchestrator-handoff.sh`; after a compaction it is told to reload the skill and re-read its rules, and its Stop hook holds it to the inbox wait.
  - Cost: one rerun of `mix gatehouse.openspec.skills --role operator --agents claude` in the product's checkout after the pin raise; an existing hand-written `lagrange-loop` entry is reported as foreign and left.
  - Escape hatch: `--uninstall` removes both entries; `claude mcp add` still sets the entry by hand.
- Generic: any product whose estate names a loop host gets the same plugin entry and ssh MCP entry, with no product name in the installer.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-10305`, `coding-loop/FR-10306`, `coding-loop/FR-10307` (added); `coding-loop/FR-198` (the hook's client session and S10).

The apps touched: gatehouse_openspec.
