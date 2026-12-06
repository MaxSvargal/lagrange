## Why

The owner, 2026-12-06: "28 tasks a day ... raise it, without more hardware or paid accounts; aim for hundreds of closed tasks." The orchestrator measured the RESHER loop on 178 that day (`mix lagrange.loop prepared --days 2`): 78 checkout preparations, wall median 531 s and 90th percentile 1949 s, CPU median 5.7 s, seed hit 74%. The wall is waiting, not work. `status` and `metrics` printed `waiting for the build lock of ~/.cache/lagrange-mix/resher/build-<sha>-dev/_build/dev`, and 4 alerts named the harness `not_ready` (dependencies).

On 178 `mix` is `lagrange-mix` (`coding-loop/FR-1919`, `deployment/FR-1676`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:9-14` on `baca39ef6`). A slot's preparation (`Lagrange.Loop.Worktree.prepare/2`, `packages/lagrange_loop/lib/lagrange/loop/worktree.ex:16` on `baca39ef6`) runs `mix deps.get`, `mix compile` and `mix gatehouse.githooks`, and then the ready check (`coding-loop/FR-832`) runs `mix deps.loadpaths --no-compile`. Each one goes through the shim as its own seat run on a check host, and each waits for a free seat in the queue the red gates fill (M2: 77% of gate time not green). None of them leaves anything in the slot: the shim brings back only work-tree files, "`_build` and `deps` never", and `core.hooksPath` is set in the seat's clone. Every seat already fetches its own deps whenever `mix.lock` moves (`deployment/FR-1619`) and builds in its own warm build. So the four to six round trips of a preparation buy nothing, and a seat whose deps fetch fails turns the slot take into `not_ready`.

The build lock is the shim's own. `mix lagrange.loop` runs here on a build the seat compiled for the tree (`build-<tree>-<env>`), shared by every loop VM of that tree. Mix's deps check, which runs before Mix can find a task a dependency defines, takes that build's lock and recompiles path dependencies whose sources look newer than their manifests. One VM's check therefore holds every other VM's start, `status` and `metrics` included.

## What Changes

- **`coding-loop/FR-2060`: a checkout on a host whose `mix` is `lagrange-mix` is prepared without a mix command.** The preparation runs no step and no ready check, records its `prepared` event with `remote: true`, and is ready. The seat that runs a later command refreshes its own deps before it (`deployment/FR-1619`), so not_ready no longer starts at the slot take. A host whose `mix` is the toolchain's prepares as before. `Lagrange.Loop.Worktree.seat_built?/1` is the one test of that, and `Lagrange.Loop.Gate` reads it too.
- **`coding-loop/FR-2061`: each preparation records the wall of each step.** The `prepared` event holds `steps_ms`, and the report gives each step's median (`steps_median_ms`) and the count of preparations that ran no mix command. The CLI prints both.
- **`coding-loop/FR-2062`: the loop's own VM on the seat's build takes no build lock.** The shim starts it as `mix do deps.loadpaths --no-deps-check --no-compile + ARGS`. The build was compiled by the seat for exactly that tree and `mix.lock`, so the check has nothing to find. With no deps check, no loop command on the shim's build, read-only or not, takes the shared lock.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2060`, `coding-loop/FR-2061`, `coding-loop/FR-2062` (added), narrowing `coding-loop/FR-1919` (a slot's preparation runs nothing, rather than running on a seat) and extending `coding-loop/FR-451` and `coding-loop/FR-509`.

## Non-Goals

- A per-slot copy-on-write build seeded from the base's last green build. On a host whose mix is the shim the slot needs no build. On a building host the warm seed of `coding-loop/FR-446` to `FR-448` already does that.
- The warm seed's own work on a shim host (`Lagrange.Loop.Warm`), which this change leaves as it is.
- The retries of `the gate's harness failed` (M6, 35 runs) that do not come from a preparation; they need the runs' logs.

## Metric

- `mix lagrange.loop prepared --days 2` on 178: wall median 531 s and 90th percentile 1949 s on 2026-12-06. After landing, expected under 60 s and under 180 s, with `without a mix command` equal to the count.
- `harness not_ready (dependencies)` alerts from slot takes: 4 on 2026-12-06, expected 0.
- The `waiting for the build lock of ~/.cache/lagrange-mix/...` line in `status` and `metrics`: present on 2026-12-06, expected never.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Worktree` (`prepare/2`, the ready check, `seat_built?/1`), `Lagrange.Loop.Prepared` (`report/1`, `lines/2`) and `Lagrange.Loop.Gate` (its shim test reads `seat_built?/1`).
- `packages/lagrange_host`: the `lagrange-mix` shim's loop-VM start.
- 178 and every loop host of the shim take effect after landing and a converge of the loop_host role.
