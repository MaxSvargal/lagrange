## Why

RESHER's owner asked on 2026-11-04 that the loop run on a server too,
driven from the owner's own machine and from the owner's agent chat, and
that the owner's chats be able to pause and limit the loop so its coders
stay within the owner's agent subscription.
`run-a-change-through-a-coding-loop` runs a change from the terminal that
started it: a dropped SSH connection ends it, nobody hears that a task
waits, and a spent subscription reads as a success
(`cli/events.ex:724`), so the next check fails on an unchanged diff and
spends a repair. This change comes after the core because every command
here acts on the core's runs, and before the drafts that hold rules,
streams and the steward, which add targets to its holds.

## What Changes

- **A loop outlives its terminal.** `run --detach` outlives the SSH
  connection that started it, and `stop` ends it between steps. The loop,
  its worktrees, its database and its coder sit on one machine.
- **A chat drives the loop.** `mix lagrange.loop mcp` serves the loop's
  commands over MCP on standard input and output, so a person's agent
  chat drives it through SSH; a coder's session never reaches it.
- **A waiting run tells a person.** A run that starts waiting runs the
  product's `on_wait` command with the run as JSON on standard input.
- **Holds.** `pause` and `resume` take `LOOP`, `--all`, `--rule NAME` or
  `--stream NAME`; a hold names its target, reason, setter and what lifts
  it, and lets the step in progress finish. `resume` refuses an agent.
- **The machine's limits.** `limits` sets how many coder turns run at
  once on the machine and how many tokens they may spend in a rolling
  window; a limit holds the next turn, never the current one.
- **A spent subscription is a wait.** `:delegated_cli` reads the harness's
  usage-limit message as refused for `:quota` (`model-access/FR-066`),
  and the loop holds every loop on the machine until the reset time
  without spending a repair.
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

- `coding-loop`: adds `coding-loop/FR-008` to `coding-loop/FR-014`.
- `model-access`: adds `model-access/FR-066` (the CLI tier reads a spent
  subscription as a refusal).

## Impact

- `packages/lagrange_loop`: `run --detach`, `stop`, `mcp`, `on_wait`,
  `pause`, `resume`, `limits`, the holds and limits tables; `loop:` keys
  `on_wait` and `limit_wait`.
- `packages/lagrange_model_access`: `Cli.Events` classifies the harness's
  usage-limit result as refused for `:quota`.

## Consumers

- RESHER: runs the loop on its server and drives it from the owner's
  chat. Cost: an SSH entry in the chat's MCP settings and an `on_wait`
  command. Escape hatch: run the loop in a terminal.
- axonn, Reelsberry. Cost: none until they adopt the package.
