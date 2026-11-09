## Why

On the loop host on 2026-11-09 two runs waited on a person. `mix
lagrange.loop answer RUN TEXT` ran over a non-login ssh shell, where
the agent CLI is not on `PATH`. The resume exited 127, both runs became
`failed - harness fault: {:agent_exit, 127, "[]"}`, and the answer
reached no agent. The run could not be answered again, since only a
waiting run takes an answer. A person's input was lost to a defect the
platform can tolerate, which the user rule forbids.

## What Changes

- `coding-loop/FR-250`: the loop finds the agent CLI before a turn
  starts. A CLI it cannot find is its own harness fault, naming the
  executable, never an agent exit with status 127.
- `coding-loop/FR-250`: a harness fault on the turn that carries a
  person's answer leaves the run waiting on its ask, its kept diff and
  session intact and its branch where it was, with the answer in the
  log. `answer` reports that the answer was not delivered. Answering
  again delivers it.

## Non-Goals

- Delivering the kept answer by itself on the next loop start. The
  person answers again; the log holds the first answer.
- Repairing the two runs that already failed on the host.
- A configured path for the agent CLI. `--agent-cli PATH` already names
  one per command.
- Resolving the CLI inside another Unix user's environment for a turn
  that runs as that user (`coding-loop/FR-240`); there the first
  program the loop starts is checked.

## Assumptions

- A fault after the answer's first turn returned is an ordinary harness
  fault: the answer reached the agent.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-250`.

## Impact

- `packages/lagrange_loop`: `Agent.Cli.turn/2` (resolves the
  executable), `Runner.answer/4` and its first coder attempt.
