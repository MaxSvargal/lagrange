> Superseded in part 2026-11-18 by `admit-every-gate-run-through-one-seat`: turn-taking becomes part of the one queue; the last task (a person measurement) still runs.

## Why

Heavy runs take turns within one product but not across the products of
one host. MEASURED 2026-11-13 (orchestrator): the RESHER `prepush` and the
Lagrange `prepush` ran at the same time on the loop host and slowed each
other into test timeouts; RESHER's run failed 8 tests, mostly
`GenServer.call` and property timeouts, and had to run again. None of the
failures was a code fault.

`testing/FR-935` bounds heavy runs per lock port, and
`deployment/FR-243` (in `budget-each-loops-machine-share`) gives each
tenant its own `GATEHOUSE_HEAVY_PORT`, so heavy runs "take turns within a
tenant and never across tenants". That is right for a host with room for
two runs; the loop host (16 cores, 31 GB) did not have it for two full
`prepush` runs.

## What Changes

- A host may declare how many heavy runs it holds at once across every
  product, `GATEHOUSE_HOST_HEAVY_RUNS` (default: no host bound, as
  today). A heavy run takes its product's turn and then one host seat;
  a waiter prints the product and run that hold the seats
  (`testing/FR-1231`).
- The `loop_host` role writes the host bound into every tenant's loop
  environment and its `prepush` units, from a role default of 1 on hosts
  under 32 GB, and a product's own `prepush` runs through
  `mix gatehouse.heavy` so it takes the same seat.

## Non-Goals

- Priorities between products: the first waiter goes first.
  `give-the-main-proof-priority-on-a-loop-host` weighs the proof against
  loop work inside one product.
- Changing `deployment/FR-243`'s per-tenant ports; the host seat is an
  extra bound on top of them.
- Light runs (a lane's suite, `precommit`), which take no host seat.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: ADDED `testing/FR-1231`, heavy runs take turns across a
  host's products when the host declares a bound.

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run.ex`: a host seat taken
  after the product's port, on its own port range.
- `packages/lagrange_host/priv/ansible/roles/`: the `loop_host` role's
  environment files and `prepush` units carry the bound.
- A product whose `prepush` is not `mix gatehouse.run prepush` wraps it in
  `mix gatehouse.heavy --`.

## Target

0 test timeouts from co-running push gates on the loop host over 7 days,
and the wall-clock of two products' `prepush` started together within
the sum of their solo runs plus 10% (no rerun).

## Open question

With a host bound of 1, `deployment/FR-243/S1` ("both hold their turn at
once") holds only on hosts that declare 2 or more. If the owner keeps
S1 as written for every host, the bound stays opt-in per host and the
role default becomes "unset".
