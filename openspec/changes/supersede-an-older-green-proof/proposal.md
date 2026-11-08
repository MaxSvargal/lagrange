## Why

The proof of a main tip takes over two hours. When a newer main lands during it, the older proof keeps its seat and shares the machine with the newer one, both run slower, and its result is useless once the newer tip is proven: green moves to the newer tip.

## What Changes

- While `lagrange-green` waits on a proof, it checks the mirror's `main` every 30 seconds. When `main` is a strict descendant of the sha being proven it cancels the proof with `lagrange-prepush --cancel`, writes no failed marker and exits 0; the service loop then proves the new request.

## Non-Goals

- Cancelling a prepush that `lagrange-green` did not start: only the proof it waits on is cancelled.
- Faster proofs; see "Next" in the design.

## Impact

- `packages/lagrange_host`: `priv/ansible/roles/loop_host/files/lagrange-green` and `test/loop_host_prepush_test.exs`.
- Capability: `deployment`.

## Consumers

- The prepush account's `lagrange-green.service`: a burst of landings proves the newest tip sooner.
  Cost: a cancelled proof of an older tip leaves its work unfinished.
  Escape hatch: set `LAGRANGE_GREEN_SUPERSEDE_POLL` high.
