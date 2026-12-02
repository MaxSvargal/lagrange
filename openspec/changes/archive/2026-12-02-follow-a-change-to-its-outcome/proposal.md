## Why

There is no command that follows one change to its end
(`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:270`). `inbox --wait`
waits for an inbox item, `log` prints once, `watch` is the daemon. A
consumer following a run on 2026-12-01 used ssh and `tail`; its
monitors mistook each other for the loop and left 15 processes on 217.

## Evidence

- `mix lagrange.loop` subcommands (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`): no
  `follow`, no `watch --change`.
- `ps` on 217 on 2026-12-02: `tail -f /dev/null` processes up to 9 hours old.

## What Changes

- **`mix lagrange.loop follow CHANGE`** (`coding-loop/FR-1986`): prints
  the change's events as they are written, one line each, and exits when
  the change reaches an outcome: 0 landed, 10 waiting on a person, 1
  failed or stopped, 2 refused, 3 when no loop of the change is live or
  queued. `--timeout S` exits 124.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1986` (added).

## Metric

- Hand-written monitor processes on loop hosts: 15 on 2026-12-01;
  target 0, measured by `ps` on the loop hosts weekly.

## Impact

- lagrange_loop: `mix/tasks/lagrange.loop.ex`, an event reader by change.
