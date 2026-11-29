## Why

The orchestrator talks to the loop through the `lagrange-loop` MCP server.
That server is `mix lagrange.loop mcp`
(`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:308`,
`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:579`): a Mix
process that boots, compiles the checkout and takes its build lock before
it answers the first call, and runs every tool as the Mix command line
runs it (`packages/lagrange_loop/lib/lagrange/loop/mcp.ex:3`). The
documented entry is `ssh HOST 'cd /srv/PRODUCT && mix lagrange.loop mcp'`
(`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/tools.md:8`).
On the loop host, where loop worktrees compile all day, a fresh
`mix lagrange.loop` call takes 12 to 20 minutes under the build lock (reported by the orchestrator
2026-11-23, not measured), so
the orchestrator does not use it. The entry it has connected instead runs
on its workstation and answers from an empty loop (root
`/Users/.../_loop`, database `localhost`): every `status` and `inbox` is
empty and nothing says so.

The draft `cut-the-orchestrators-load-found-on-1122`, approved on
`person/approve-lessons-1122` but not yet on main, makes the
running watch serve ten commands on a socket (`coding-loop/FR-757`) and
gives the orchestrator a remote client with its identity, the revision and
a check that it reached the loop the hosts file names
(`coding-loop/FR-758`). It leaves three gaps that keep the orchestrator off
the real loop: the client is a command line, not an MCP server; the
commands the orchestrator's skill opens with (`brief --orchestrator`,
`ledger`, `escalate`, `metrics`, `roadmap`, `handoff --check`) are not
served; and nothing replaces or flags an entry that still starts Mix or
reaches an empty loop.

## What Changes

- **`coding-loop/FR-774`: the served client is the MCP server.**
  `lagrange-loop mcp --root DIR` speaks MCP on standard input and output,
  lists the commands the watch at DIR serves as tools under today's names,
  relays each call to the watch's socket and answers in seconds. It boots
  no Mix. With no watch it answers each call with an error naming the root,
  not with a 12 minute Mix fallback.
- **`coding-loop/FR-775`: the watch serves the orchestrator's routine.**
  `brief --orchestrator`, `escalate`, `ledger`, `metrics`, `roadmap` and
  `handoff --check` join the served commands, with the output and exit
  codes of the Mix command.
- **`coding-loop/FR-776`: entries point at the host, and an empty loop
  says so.** The install and `hosts add` write
  `ssh TARGET lagrange-loop mcp --root DIR`; `--check` reports an entry
  that starts Mix as stale and one that reaches a loop with no run and no
  watch as empty; `mix lagrange.loop mcp` on such a loop starts every
  reply with a line naming it.
- **`deployment/FR-554`: the loop host admits the orchestrator's key to
  the loop commands only.** The loop host role writes each key of
  `lagrange_loop_orchestrator_keys` into the loop owner's authorized keys
  with a forced command that runs only `lagrange-loop` commands.

## Non-Goals

- The socket, its ten commands and the CLI client's Mix fallback:
  `coding-loop/FR-757`. This change adds commands to the socket and an MCP
  mode to the client.
- The actor `orchestrator`, the revision read and retry, the first reply
  line naming host, root and revision, and the refusal of a loop at another
  root: `coding-loop/FR-758`. The MCP mode inherits all four.
- One flag vocabulary: `coding-loop/FR-759`.
- The hosts file and the install of one entry per harness:
  `coding-loop/FR-404`, `coding-loop/FR-405`. This change only changes the
  command the entry runs and what `--check` reads.
- Delegating a brief to another account: draft
  `automate-the-orchestrators-routine-found-on-1123` (`coding-loop/FR-768`,
  branch `draft/automate-routine-1123`).
- Making the watch's own answers faster: draft branch
  `draft/perf-platform-1123`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-774` to `coding-loop/FR-776` (added).
- `deployment`: `deployment/FR-554` (added).

## Assumptions

- `coding-loop/FR-757` and `coding-loop/FR-758` land first; this change
  extends their socket and client.
- The orchestrator's workstation reaches the loop host over SSH with a key,
  as `hosts check` does today.

## Consumers

- Lagrange: its loop on `dev1` (`/home/dev1/loops/lagrange`) is the
  measured case.
  Cost: one MCP mode in the client, six served commands, a changed
  install line, one authorized-keys task.
  Escape hatch: the old entry still works; `loop: [serve: false]` turns
  the socket off as before.
- RESHER: its loop on `dev1` (`/home/dev1/loops/resher`) gets the same
  entry once it moves its pin.
  Cost: none before it moves its pin.
  Escape hatch: the same.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Wall time of an MCP `status`, `inbox`, `answer` or `priority` on the loop host | 12 to 20 min (reported 2026-11-23) | under 5 s |
| Orchestrator entries that reach an empty loop and say nothing | 1 (2026-11-23) | 0 |
| Mix processes started on the loop host by an MCP call | 1 per server start | 0 |
