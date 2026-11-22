## ADDED Requirements

### Requirement: `coding-loop/FR-774` - the served client is the loop's MCP server on its host

`lagrange-loop mcp --root DIR`, the client of `coding-loop/FR-757` in MCP
mode, SHALL speak the protocol of `Lagrange.Loop.Mcp` on standard input
and output without booting Mix, compiling or waiting on a build lock. It
SHALL list as tools exactly the commands the watch at DIR serves, under
the names and descriptions `Lagrange.Loop.Mcp` gives them, relay each
`tools/call` to the watch's socket and return the reply as the tool's
result, marked `isError` when the served exit code is not 0. Its
`initialize` result SHALL carry the host, root and revision of
`coding-loop/FR-758`, and every act SHALL be recorded on the `mcp`
surface as actor `orchestrator`. When no watch answers within 5 seconds a
call SHALL return a result marked `isError` whose first line names the
root, says that no watch runs there and names the command that starts it;
the MCP mode SHALL NOT fall back to the Mix command.

#### Scenario: a priority while the build lock is held {#coding-loop/FR-774/S1}
- **GIVEN** a running watch at DIR, another process holding the build lock of DIR's checkout, and a `mix` stub on `PATH` that records each call
- **WHEN** an MCP client sends `initialize`, then `tools/call` of `priority` with `CHANGE 5` through `lagrange-loop mcp --root DIR`
- **THEN** the result arrives within 5 seconds, the priority is written by actor `orchestrator` on the `mcp` surface, and the stub recorded no call

#### Scenario: no watch, an error and no Mix {#coding-loop/FR-774/S2}
- **GIVEN** a loop at DIR whose watch is stopped and the same `mix` stub
- **WHEN** the client is sent `tools/call` of `status`
- **THEN** within 6 seconds the result is marked `isError`, its first line names DIR and the command that starts the watch, and the stub recorded no call

#### Scenario: the tools are what the watch serves {#coding-loop/FR-774/S3}
- **GIVEN** a running watch at DIR on host `dev1`, revision 31
- **WHEN** the client is sent `initialize` and `tools/list`
- **THEN** `serverInfo` names `dev1`, DIR and revision 31, and the tool names equal the watch's served commands, each with the description `Lagrange.Loop.Mcp` gives it

### Requirement: `coding-loop/FR-775` - the watch serves the orchestrator's opening and routine commands

While a loop's watch runs, its socket SHALL also answer `brief
--orchestrator`, `escalate`, `ledger`, `metrics`, `roadmap` and `handoff
--check`, with the arguments, output and exit codes of the Mix command,
under the rules of `coding-loop/FR-757`. `handoff` without `--check`
SHALL stay a Mix command and SHALL NOT be listed by the MCP mode of
`coding-loop/FR-774`.

#### Scenario: the opening picture from the watch {#coding-loop/FR-775/S1}
- **GIVEN** a fixture loop with two runs, an inbox item and a ledger entry, and its running watch
- **WHEN** `brief --orchestrator --json`, `roadmap` and `metrics --days 1 --json` are sent to the socket and run as Mix commands
- **THEN** each pair has equal output and equal exit codes

#### Scenario: a ledger write and an escalation through the socket {#coding-loop/FR-775/S2}
- **GIVEN** the same loop and watch
- **WHEN** `ledger put note k1 "text" --rev R` and `escalate ITEM` are sent to the socket
- **THEN** both exit 0, the ledger lists `k1`, the item is addressed to the person, and `handoff` without `--check` is answered as not served

### Requirement: `coding-loop/FR-776` - a harness entry reaches the host's served loop, and an empty loop says so

`mix lagrange_gen.install` and `hosts add` SHALL write each entry of
`coding-loop/FR-405` as `ssh -o BatchMode=yes TARGET lagrange-loop mcp
--root DIR`, with TARGET and DIR from the hosts file. `mix
lagrange_gen.install --check` and `hosts check` SHALL report an entry
whose command runs `mix lagrange.loop mcp` as `stale`, printing the
replacement line, and an entry whose loop holds no task run and has no
watch present as `empty`, naming the loop's root and database. When `mix
lagrange.loop mcp` serves a loop that holds no task run and no watch is
present, every tool result SHALL begin with the line `empty loop at ROOT
(database HOST/NAME): no run and no watch`, followed by the loop hosts the
hosts file records for the product.

#### Scenario: the install writes the served entry {#coding-loop/FR-776/S1}
- **GIVEN** a scratch product with one recorded host `dev1` (`dev1@host.test`, dir `/home/dev1/loops/p`) and Claude Code detected
- **WHEN** `mix lagrange_gen.install --yes` runs
- **THEN** the user-scope entry `lagrange-loop` runs `ssh -o BatchMode=yes dev1@host.test lagrange-loop mcp --root /home/dev1/loops/p`

#### Scenario: an old entry is stale {#coding-loop/FR-776/S2}
- **GIVEN** a user-scope entry `lagrange-loop` that runs `ssh dev1@host.test 'cd /srv/p && mix lagrange.loop mcp'`
- **WHEN** `mix lagrange_gen.install --check` runs
- **THEN** it reports the entry `stale` with the replacement line and changes nothing

#### Scenario: an empty loop names itself {#coding-loop/FR-776/S3}
- **GIVEN** a checkout whose loop database `lagrange_loop_dev` on `localhost` holds no task run, no watch running, and a hosts file recording `dev1`
- **WHEN** `mix lagrange.loop mcp` is sent `tools/call` of `status`
- **THEN** the result's first line reads `empty loop at ROOT (database localhost/lagrange_loop_dev): no run and no watch` and the next names `dev1`
