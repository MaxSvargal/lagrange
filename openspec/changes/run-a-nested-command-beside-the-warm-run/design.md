## Context

A light gate that finds every seat busy runs in the warm checkout of its host. The gate's steps start `mix` again, and each start comes back through the shim.

## Evidence

Process tree on 178, 2026-12-29 17:14: `lagrange-mix-seat` in `.cache/lagrange-mix/warm/resher`, below it `mix deps.unlock --check-unused` with `LAGRANGE_MIX_RUN=local:668654`, asleep between polls for 582 s. Its error file read `run mix-2287272 of resher queued 4`.

## Decisions

- **D1. Three marks decide**: the run's mark is `local:PID`, PID lives, and the directory is in the warm checkout. A command elsewhere, such as in a tree the gate cloned, keeps the usual route.
- **D2. The real mix is called in place of the shim.** The parent has set the environment and the lowest priority, so nothing is set again.

## Risks / Trade-offs

- [A heavy command started so runs on the loop host] -> only light gates enter the warm checkout, and their steps were already meant to run there.

## Forward review

### Related changes

- `make-the-warm-checkout-from-the-loops-seed` (`deployment/FR-12240`): makes the checkout; unchanged.
- `run-a-light-gate-locally-when-the-check-host-is-busy` (`deployment/FR-2022`): sends the gate there; this change completes it for the commands the gate starts.

### Options

Two-way door: one function of the shim. The other way, a list of commands that never ask for a seat, would need a row for each step a product adds.

### Load and time budget

No new work: the command ran on a seat before.

### Complexity

One predicate in the shim.

### Resource bounds

The nested command lives in its parent's room and control group.

### Recursion and re-entry

A nested command may start a further one: it carries the same mark and runs beside the same parent. The shim is left at once each time, so it never waits for a lock its own parent holds.

### Failure and degraded mode

When the parent has ended, or the host has no warm checkout, the command takes its usual route.

### Security and tenancy

None: the same account runs the same tree.

### Public interface

None.

### Observability

A nested command writes no row of the seat queue; its time is part of the parent's step in the gate's verdict row.

### Second and third step

Count the seat queue's entries that a local run started; after this change there are none.
