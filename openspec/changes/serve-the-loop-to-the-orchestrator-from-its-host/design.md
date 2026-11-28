## Context

`Lagrange.Loop.Mcp` is a stdio JSON-RPC server inside a Mix process; each
tool runs one `mix lagrange.loop` command in that process. The approved
`coding-loop/FR-757` puts a socket on the running watch and a client
script beside it that boots nothing. This change makes that client speak
MCP, widens what the watch serves to what the orchestrator calls, and
moves the harness entries onto it.

## Evidence

- MEASURED 2026-11-23 00:58 MSK on 130.17.17.61 (`dev1` and `dev2`, 16
  cores): one-minute load 77.4, 4.8 per core.
- MEASURED 2026-11-23 on the same host: `mix gatehouse.openspec.id_next
  coding-loop --peek` in a built clone whose `_build` was 3 commits off
  `origin/main` took 3 min 44 s wall (8 min 35 s user) before it printed
  a line. A Mix boot of a loop checkout on the loop host pays at least
  that, and the build lock adds the wait for whichever compile holds it.
- Reported by the orchestrator, 2026-11-23: a fresh `mix lagrange.loop`
  call on `dev1` takes 12 to 20 minutes; the connected `lagrange-loop` MCP
  entry answers from root `/Users/.../_loop` with database `localhost`,
  a loop with no run.
- MEASURED 2026-11-23 from `origin/main`: the MCP server is started only
  by `mix lagrange.loop mcp`
  (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:197`), and the
  orchestrator skill documents only that entry
  (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/tools.md:8`).
- MEASURED 2026-11-23 from `person/approve-lessons-1122`: the approved
  `coding-loop/FR-757` serves `status`, `inbox`, `log`, `priority`,
  `answer`, `decide`, `pause`, `resume`, `withdraw` and `limits`; the
  skill's opening calls `brief --orchestrator` and its routine calls
  `ledger`, `escalate`, `metrics` and `roadmap`, none of them served.

## Decisions

### D1. The MCP mode is a framing over the socket (`coding-loop/FR-774`)

The client already sends one command line to the socket and prints the
reply. In `mcp` mode it reads JSON-RPC lines, answers `initialize` and
`tools/list` itself, and turns each `tools/call` into one socket request
whose text becomes the tool result, `isError` when the served exit code is
non-zero. Tool names and descriptions are read from the watch with one
`tools` request at start, so they cannot drift from `Lagrange.Loop.Mcp`'s
table; the watch answers it from that table filtered to what it serves.
`initialize` returns the host, root and revision of `coding-loop/FR-758`
in `serverInfo`. Rejected: a second server in the watch speaking MCP on
the socket (the framing would then live twice, once in Elixir for the
socket and once in the Mix server).

No Mix fallback in this mode: an MCP call that blocks 12 minutes stalls
the chat and its other tools, while an error naming the root lets the
orchestrator start the watch or wait. The CLI mode keeps FR-757's
fallback.

### D2. Six more served commands (`coding-loop/FR-775`)

Each is a read of state the watch already holds or a write through the
same Ash actions the Mix command uses; the watch runs them in its own
node as it runs `priority` under FR-757. `handoff` is served only with
`--check`, which reads; the write form stays a Mix command because it
ends a client's session.

### D3. Entries and the empty loop (`coding-loop/FR-776`)

The install already keeps one entry per host and harness. It now writes
`ssh -o BatchMode=yes TARGET lagrange-loop mcp --root DIR`. `--check`
reads each entry's command: one that runs `mix lagrange.loop mcp` is
`stale`, with the replacement line. It then calls `status --json` through
the entry; a loop with zero task runs and no watch present is `empty`,
naming its root and database. `mix lagrange.loop mcp` itself prefixes
every reply on such a loop with one line, so an entry nobody re-checked
still tells the chat what it reached.

### D4. A forced command for the orchestrator's key (`deployment/FR-554`)

`gate_clients.yml` already writes restricted keys for the gate clients
(`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/main.yml:63`).
The same task file writes each orchestrator key with
`restrict,command="/usr/local/bin/lagrange-loop --ssh"`; `--ssh` runs
`$SSH_ORIGINAL_COMMAND` only when it starts with `lagrange-loop ` and
refuses anything else with one line. `hosts check`'s read-only command
becomes `lagrange-loop status --json`, so the check works through the
same key.

## Risks / Trade-offs

- A watch that is down makes every MCP call an error until it restarts.
  That is the intended signal; `status` through the CLI still falls back.
- A served command whose output differs from the Mix command is a defect
  of FR-757's equality rule, tested per command in FR-775's scenarios.
