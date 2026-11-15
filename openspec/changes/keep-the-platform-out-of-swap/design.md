## Context

See proposal.md, Why. MEASURED 2026-11-14 15:20 UTC on Axonn's production
host (`130.17.18.224`, read-only ssh): MemTotal 7941 MB, swap 8191 MB with
3156 MB used, `vm.swappiness` 10.

| Unit | `MemorySwapMax` today | In swap |
|---|---|---|
| `postgresql@18-platform.service` | 992M (`lagrange_swap_max_mb`, 1/8) | 930 MB |
| `postgresql@18-tenants.service` | 992M | 292 MB |
| `axonn.slice` (both release slots) | none | 703 MB |
| user sandbox slice | 992M | 991 MB |

The platform cluster holds a `MemoryLow` floor of 992M and uses 717 MB
resident, so the floor did not keep 930 MB of it out of swap: the floor
protects against reclaim by siblings, not against the swap-out that
global pressure and `swappiness` choose. With every bound at 1/8 the
kernel sees no preference between a database page and a preview's.

## Goals / Non-Goals

Goals: the pages people's requests touch stay in memory; swap is spent on
sandboxes first. Non-goals: the proposal's.

## Decisions

### D1. Three rows replace the one

`lagrange_swap_max_mb` stays as the sandbox slice's row (1/8). New rows
`lagrange_platform_swap_max_mb` (1/32) for `product.slice-20-memory.conf.j2`
and the platform cluster, and `lagrange_tenants_swap_max_mb` (1/16) for the
tenants cluster, chosen in `postgresql-memory.conf.j2` by
`lagrange_cluster.name` as `MemoryMin` already is.

1/32 of an 8 GB host is 248 MB: room for idle backends and cold BEAM
pages, not for the working set. The tenants cluster gets twice that
because it serves every tenant application and has no floor.

Alternative: `MemorySwapMax=0` for the platform. Rejected: an idle backend
or a cold code page then holds RAM a sandbox could use, and the kernel
must kill sooner.

Alternative: raise `MemoryLow`. Rejected: the floor already exceeds the
cluster's use (see Context); it does not steer swap-out.

### D2. The refusal sits in `swap_and_oom`

The task that already refuses a sandbox `MemoryHigh` below the slice's
`memory.current` also sums the bounds it writes (the serving slice, two
clusters, the sandbox slice) and the `MemorySwapMax` that other products'
`*.slice` units already hold on the host (`systemctl show`), against the
swap file's size, and fails in `--check` before any unit changes, naming
each. A shared host (Reelsberry beside Axonn) converges each product
separately, so one product's run cannot see the other's bounds in its own
variables; it reads them from systemd.

### Reuse record (Principle XI)

- `roles/confinement` budget rows and `swap_and_oom.yml`: adopted, this is
  FR-017's one place.
- `postgresql-memory.conf.j2`'s per-cluster branch: adopted for the
  tenants row.
- `harden-the-shared-host`'s planned product slice `MemoryHigh`/`MemoryMax`:
  not adopted, it bounds memory, not swap; the two compose.
- systemd `ManagedOOMSwap=`: not adopted, it kills on swap use instead of
  bounding it.

## Risks / Trade-offs

- [Less swap for the platform means more reclaim from sandboxes under
  pressure] → FR-017 already ranks sandboxes below the platform; oomd kills
  a preview, which restarts.
- [The tenants cluster's bound is too small for a host with many tenant
  databases] → the row is overridable per inventory; `A8` reports stalls.
- [The sandbox slice is already at its bound: 991 MB in swap of 992M
  (Context)] → it cannot swap more, so pressure the platform no longer
  swaps out falls on the sandbox slice's reclaim, its `MemoryHigh`
  throttle and oomd, which is FR-017's ranking. Raising the sandbox bound
  is not part of this change; task 4.1 measures the host after converge
  and the numbers decide whether a later change raises it.
- [Lowering a bound does not bring swapped pages back] → they return as
  they are touched; no restart (FR-396/S3).

## Migration Plan

The next converge of each product host writes the drop-ins and reloads
systemd. Rollback: set `lagrange_platform_swap_max_mb` and
`lagrange_tenants_swap_max_mb` to `lagrange_swap_max_mb` in the inventory
and converge.
