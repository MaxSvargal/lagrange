## Why

A coder turn that stops writing output waits forever. `Lagrange.Loop.Agent.Cli`'s `collect/5` (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:242-268`) is a `receive` with no `after`. It ends only on an event the budget hook halts on, or on the CLI's exit. A CLI hung on a network call, or waiting on a prompt it can never get, holds its loop, its slot and its worktree with no item for anyone. The watch's `stall` item (`Lagrange.Loop.Health.stall/3`) opens only when the loop is idle with work, not while a turn is live.

## What Changes

- `loop: [silent_minutes:]` (default 30, `nil` for no deadline) is how long a turn may go without a line of output. The default is three times the longest Bash call a lane makes (600000 ms), so a long gate run inside a turn does not trip it.
- Past the deadline, `collect/5` stops the CLI as a budget halt does (`stop/1`). The turn returns `{:error, {:agent_silent, minutes, tail}}`, which the runner records as a `harness_fault` with an ask (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1854-1855`), as it does `{:agent_exit, ...}`.
- `Lagrange.Loop.Config`'s moduledoc names the key beside `slot_wait_minutes:`.

## Non-Goals

- Stopping the CLI's own child processes. `stop/1` signals the CLI, which `exec` makes the port's process. A process group for the turn is its own change.
- A deadline on the whole turn's wall time. `max_turns:` and the spend ceilings bound a turn that is working.
- `stop-waiting-inside-a-coder-turn`, which is approved and changes what a coder waits on inside a turn, not how long the harness listens.

## Impact

- `packages/lagrange_loop`: `agent/cli.ex`, `config.ex` and a new test.
- A turn silent for 30 minutes ends as a harness fault instead of hanging.

## Consumers

- RESHER: `config/config.exs` runs the loop (`config :lagrange_loop`); a turn silent for 30 minutes now parks with a harness-fault ask instead of holding its slot.
  Cost: none, no call change.
  Escape hatch: `loop: [silent_minutes: nil]` restores no deadline.
- Axonn: `.gatehouse.exs` loads `Lagrange.Loop.Config`, as above.
  Cost: none.
  Escape hatch: as above.
