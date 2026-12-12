## Why

The loop host 178 (64 vCPU) ran at load 65 to 147 on 2026-12-11 while 130 (16 cores) sat at 2.5. Four costs of its own seats feed that load (numbers in `## Evidence`), and the specs allow each:

- `coding-loop/FR-1979` (draft `refuse-or-repair-another-accounts-files-in-a-loop-slot`) has a pool account's turn copy, before it runs (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:47`), every `deps/` file another pool account owns. The accounts take turns in one slot, so each turn copies the whole tree the last account copied.
- `deployment/FR-1681` (`make-the-check-host-judge-each-tree-once`) prefers the free seat on the bundle's base and then takes the first free seat, whatever lock its deps were fetched for. A seat on an old lock fetches and compiles every dependency.
- `testing/FR-019` and `testing/FR-1498` start the test PostgreSQL in the account's rootless Docker and reach it over a published port, so every query crosses rootlesskit and `docker-proxy`.
- `testing/FR-1284` and `testing/FR-1478` give a VM the cores over its seats or its weight, but no lane-gate run gets a seat count or a weight, so each takes every core unless its row pins `+S`.

## Evidence

- 178, 2026-12-11: `rootlesskit` with `slirp4netns` 37% and `docker-proxy` 31% of a core each, steady, for the PostgreSQL containers of the seats.
- 178: `find deps -type f ! -user ... -exec cp -p` under `lagrange-as` ran 47 min (pids 162299, 769828). The lagrange slot `_loop/slots/lagrange-95db3236/1` held 10,925 files under `deps/`, every one owned by `dev1bel` and 10,916 of them group-writable (664 or 775), so the next account would copy all of them.
- 178 lane-gate seats of `lagrange`: seats 1 and 2 on lock `fc8a0a56`, seat 7 on `65c1931a`, 12 on `6bcaaedd`, 16 on `1480b69e`, 20 and 24 on `3144de97`. The last logs of seats 12, 16, 20 and 7 show 74, 53, 55 and 28 `Generated ... app` lines, a dependency compile; 17 other seats show 0 to 5.
- 178 `lane-gate-lagrange.env`: 24 seats, `ERL_AFLAGS='+S 8:8 +SDcpu 8:8'` from the row; `lane-gate-resher.env` 10 seats, the same flags: 34 seats of 8 schedulers on 64 cores. 130: 16 cores, same rows.

## What Changes

- **A turn copies none of the slot's deps (`coding-loop/FR-1979`, rewritten in its draft).** `deps/` is the pool's one tree, written in place through the worktree's group, which `coding-loop/FR-514` sets after every turn. The copy loop goes from the as-user script.
- **A claim takes a seat on the bundle's lock first (`deployment/FR-9171`).** Before the base-only pass of `deployment/FR-1681`, a free seat on the base and the bundle's lock, then a seat on that lock, is taken.
- **The test server answers on a Unix socket (`testing/FR-9172`).** On Linux the server's `/var/run/postgresql` is a host directory and the run URL names its socket; TCP stays for a server without it and for the template's `mix` build.
- **A lane-gate run carries its budget (`deployment/FR-9173`).** `GATEHOUSE_BUDGET_CORES` and `GATEHOUSE_RUN_WEIGHT` from `lagrange_loop_lane_gate_budget`: a light run gets `+S 4:4` on 64 cores and on 16 (cores over cores / 4), a heavy run `+S 16:16` on both. No new setting.

## Non-Goals

- Overflow to 130, the busy-wait flags and queue wall time: draft `relieve-the-loop-host-under-load` (`FR-9162`, `FR-2637`, `FR-9163`).
- The row `+S 8:8` on 178 and 130 stays until its operator drops it from the fleet file: `testing/FR-1284/S2` keeps an operator's value.
- Copying a warm build between seats: a seat's manifests hold its own clone's paths.

## Capabilities

- `deployment`: adds `deployment/FR-9171` and `deployment/FR-9173`.
- `testing`: adds `testing/FR-9172`.
- `coding-loop`: `coding-loop/FR-1979` rewritten in `refuse-or-repair-another-accounts-files-in-a-loop-slot`.
