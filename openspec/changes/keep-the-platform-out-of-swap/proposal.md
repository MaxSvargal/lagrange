## Why

`deployment/FR-017` gives the host swap and bounds each sandbox's share of
it, but leaves the platform's serving slice with no bound and gives each
PostgreSQL cluster the same 1/8 of MemTotal as all the sandboxes together.
On 2026-11-14 a product host held 3.1 GB in swap: 1.3 GB of it PostgreSQL's,
930 MB from the platform cluster alone, and 703 MB from the serving slice.
When those pages are needed again every request waits on disk, so a
sandbox burst became a host-wide stall at 37% `full` (design.md, Context).

## What Changes

- The platform's serving slice gets a swap bound, `MemTotal / 32`.
- The platform cluster's swap bound drops from `MemTotal / 8` to
  `MemTotal / 32`; the tenants cluster's to `MemTotal / 16`.
- The sandbox slice keeps `MemTotal / 8`, so pressure is relieved by
  swapping and reclaiming sandboxes first.
- Provisioning refuses a budget whose swap bounds together exceed the
  host's swap.

## Capabilities

### New Capabilities

### Modified Capabilities

- `deployment`: adds `deployment/FR-396` (the platform and its databases
  hold small swap bounds below the sandboxes').

## Non-Goals

- The memory floors, `MemoryHigh` or `MemoryMax` of any unit: FR-017's rows
  are unchanged.
- A co-hosted guest product's slice budget: `harden-the-shared-host` owns
  it.
- Sandbox admission and launch limits: Axonn's
  `admit-sandboxes-below-the-throttle-line`.
- Swapping pages back in on converge: lowering a bound below what a unit
  already holds in swap only stops further swap-out.
- Swap file size, zswap pool or `vm.swappiness`.

## Impact

- `packages/lagrange_host/priv/ansible/roles/confinement/defaults/main.yml`
  (three swap rows), `templates/postgresql-memory.conf.j2`,
  `templates/product.slice-20-memory.conf.j2`, `tasks/swap_and_oom.yml`
  (the refusal), `molecule/cohost/vars/host.yml`.
- Every product host on its next converge. People see faster pages under
  pressure; previews may be throttled or restarted sooner, as FR-017
  already intends.

## Consumers

- Axonn: `ops/ansible` converges its production host through this role
  (`lagrange_host` pin in `mix.lock`).
- Reelsberry: shares the host through the same role and benefits from the
  same bounds on the shared clusters.

Cost: three budget rows in the role's defaults and one preflight check.
Escape hatch: a product's inventory sets any of the three rows.
