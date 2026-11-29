## Why

The coder is a `claude -p` process spawned through a port
(`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:88`) that reads
its prompt from a file, so it outlives a loop whose process ends. On
2026-11-30 the loop of `green-the-suites-on-the-placement-pin` ended
while its coder and the coder's `mix test` kept running in Axonn slot 4
for 40 minutes; the next loop took the slot and `git clean` failed with
"failed to remove tmp/test-tenant-storage/...: Directory not empty"
(`packages/lagrange_loop/lib/lagrange/loop/slot.ex:171`), so
`trim-the-slow-axonn-tests` ended failed before its first turn.

## What Changes

- Before a slot is switched to its next loop, the processes whose working
  directory lies inside the slot are stopped (TERM, then KILL after a
  grace period), and the event names how many.
- A slot whose `git clean` still fails is cleaned once more after the
  stop, so a leftover writer never fails the next loop.

## Consumers

- Axonn: `packages/lagrange_loop/lib/lagrange/loop/worktree.ex` places every
  Axonn loop in a slot of the 217 pool.
- Lagrange's own loops on the same host, through the same
  `packages/lagrange_loop/lib/lagrange/loop/slot.ex`.

Cost: one private function in `Slot` and one event field.
Escape hatch: a host without `/proc` (macOS) skips the stop and keeps today's behaviour.

## Impact

`packages/lagrange_loop/lib/lagrange/loop/slot.ex` and its test.
