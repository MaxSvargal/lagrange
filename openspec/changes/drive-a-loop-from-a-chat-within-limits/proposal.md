## Why

RESHER's owner asked on 2026-11-04 that the loop run on a server too,
driven from the owner's own machine and from the owner's agent chat, and
that the owner's chats be able to pause and limit the loop so its coders
stay within the owner's agent subscription.
`run-a-change-through-a-coding-loop` runs a change from the terminal that
started it: a dropped SSH connection ends it, nobody hears that a task
waits, and a spent subscription reads as a success
(`cli/events.ex:713`), so the next check fails on an unchanged diff and
spends a repair. This change comes after the core because every command
here acts on the core's runs, and before the drafts that add targets to
its holds, such as the change-request breaker.

## What Changes

- **A loop outlives its terminal.** `run --detach` outlives the SSH
  connection that started it, and `stop` ends it between steps. The loop,
  its worktrees, its database and its coder sit on one machine.
- **A chat drives the loop as its orchestrator.** `mix lagrange.loop
  mcp` serves the loop's commands over MCP on standard input and output,
  so a person's agent chat drives it through SSH; a coder's session never
  reaches it. The chat acts for the person with `--by orchestrator`, and
  `log` names who acted.
- **Questions go to the orchestrator first** (`coding-loop/FR-054`). The
  runner addresses each item: the escalation list to the person through
  the product's `on_wait` command, everything else to the orchestrator's
  queue, read with `inbox`. The orchestrator answers, replans or
  escalates; it cannot decide a person's item. With no chat open its
  items wait and hold only their own change.
- **The inbox says what waits, and on whom** (`coding-loop/FR-037`),
  each item with its addressee, reason and evidence.
- **Holds.** `pause` and `resume` take `LOOP` or `--all`; a hold names its
  target, reason, setter and what lifts it, and lets the step in progress
  finish. `resume` refuses an agent.
- **The machine's limits.** `limits` sets how many coder turns run at
  once on the machine; a limit holds the next turn, never the current
  one.
- **Deferred:** `--rule` and `--stream` holds and the token window; see
  the design's Deferred section.
- **A spent subscription is a wait.** `:delegated_cli` reads the harness's
  usage-limit message as refused for `:quota` (`model-access/FR-066`),
  and the loop holds the loops on that account until the reset time
  without spending a repair; a loop on another account keeps running.
- **Several chats, one decision.** The loop's database decides each
  command, so a second answer to an ask is refused, not applied.

## Non-Goals

- A chat that runs tasks itself. The person's chat drives the loop's
  commands; scheduling, state, grading and bounds stay in the loop.
- Notifying through the platform's member notifications.
- Reading the subscription's own meter, which is not readable.
- A web page of runs. `status`, `log` and the MCP server cover it until a
  second product asks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-008` to `coding-loop/FR-014`,
  `coding-loop/FR-037` and `coding-loop/FR-054`.
- `model-access`: adds `model-access/FR-066` (the CLI tier reads a spent
  subscription as a refusal).

## Impact

- `packages/lagrange_loop`: `run --detach`, `stop`, `mcp`, `on_wait`,
  `pause`, `resume`, `limits`, `inbox`, `escalate`, `--by orchestrator`,
  the addressee table, the inbox, the holds, limits and presence tables;
  `loop:` keys `on_wait` and `limit_wait`.
- `packages/lagrange_model_access`: `Cli.Events` classifies the harness's
  usage-limit result as refused for `:quota`.

## Consumers

- RESHER: runs the loop on its server and drives it from the owner's
  chat. Cost: an SSH entry in the chat's MCP settings and an `on_wait`
  command. Escape hatch: run the loop in a terminal.
- axonn, Reelsberry. Cost: none until they adopt the package.
