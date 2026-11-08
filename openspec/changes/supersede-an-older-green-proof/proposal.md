## Why

The proof of a main tip takes over two hours. When a newer main lands during it, the older proof keeps its seat and shares the machine with the newer one, both run slower, and its result is useless once the newer tip is proven: green moves to the newer tip.

## What Changes

- `lagrange-green` records the sha it is proving in `lagrange-green-proving` in the mirror. A run that starts while that sha is a strict ancestor of the new main tip cancels it with `lagrange-prepush --cancel`. The cancelled run writes no failed marker.

## Non-Goals

- Cancelling a prepush that `lagrange-green` did not start: a lane's or a person's prepush has no record and is left alone.
- Faster proofs; see "Next" in the design.

## Impact

- `packages/lagrange_host`: `priv/ansible/roles/loop_host/files/lagrange-green` and `test/loop_host_prepush_test.exs`.
- Capability: `deployment`.

## Consumers

- The prepush account's `lagrange-green.service`: a burst of landings proves the newest tip sooner.
  Cost: a cancelled proof of an older tip leaves its work unfinished.
  Escape hatch: delete `lagrange-green-proving` and cancel by hand.
