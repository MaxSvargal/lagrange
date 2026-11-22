## Why

A loop checkout's build and deps fall behind its own `mix.lock`, and every command started there pays for it: deliveries for the Lagrange root wait one at a time on the checkout's build lock, and a product checkout whose `deps/lagrange` differs from its `mix.lock` pin runs the CLI only with `--no-deps-check` (MEASURED 2026-11-22 on dev1, 16 cores). The converge fetches deps only when it runs (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:212`), while the checkout moves with `main` between converges.

## Evidence

- 2026-11-22, dev1: answer deliveries (`mix lagrange.loop deliver RUN`, `coding-loop/FR-462`) for the `~/loops/lagrange` root all waited on one build lock under `~/loops/lagrange/_build/dev`, so they ran one at a time while other deliveries' runs waited.
- `end-and-repair-parked-runs` (`coding-loop/FR-509`, approved, task 3.2 landed 2026-11-21) says no loop command holds the build lock while its own command runs and none compiles the project. The deliveries still serialize, so either dev1's loop runs a revision without that task, or a delivery's resumed turn and gate take the same lock; this change starts by telling which.
- 2026-11-22, dev1: a product checkout's `mix.lock` pinned `lagrange` at `6c7f0bad2` while its `deps/lagrange` held `93997f804`. Every `mix lagrange.loop` call failed the deps check until run with `--no-deps-check`. The converge's setup step runs `mix deps.get` only when the lock's hash differs from the stamp the last converge wrote; a pull of `main` that moves the lock between converges is not seen.
- The watch's own move of `main` already fetches deps when `mix.lock` changes (`Lagrange.Loop.Pin.advance/4`, `packages/lagrange_loop/lib/lagrange/loop/pin.ex:58`), but other moves do not: `Land.follow/3` after a landing (`packages/lagrange_loop/lib/lagrange/loop/land.ex:160`), the after-landing step and a person's pull move the checkout with no fetch, so the deps fall behind until the next converge.

## What Changes

- **Deps follow the lock at every tick, whatever moved the checkout** (`coding-loop/FR-741`). At each tick, before it starts anything, the watch compares the checkout's `mix.lock` with the lock its `deps/` were last fetched for, a stamp written after each successful fetch by the watch, `Pin.advance/4` and setup. On a difference it runs `mix deps.get` once under the checkout's build lock; a fetch that pins other Lagrange code than the watch runs restarts the watch as `coding-loop/FR-319` does. A failed fetch is named on one `deps:` item and in `status`, and the commands the watch starts run with `--no-deps-check` until a fetch succeeds.
- **The checkout is built once per move, not once per command** (`coding-loop/FR-742`). The watch compiles the checkout after a tick that finds its commit or deps changed since its last compile, before it starts deliveries, so each delivery finds a current build and takes no build lock (`coding-loop/FR-509`). Task 1.1 first tells which lock the deliveries of 2026-11-22 waited on.
- **Deliveries run side by side.** With the build current, the deliveries of one checkout run in parallel up to the host profile's `answers` (`coding-loop/FR-733` of `size-the-loop-database-by-its-run-units`).

## Non-Goals

- Moving a product's Lagrange pin; the steward does that.
- Changing what a converge's setup step runs, beyond writing the same deps stamp.
- A person's command run in the seconds between a move and the next tick; it still meets Mix's deps check, and the next tick fixes the deps.

## Capabilities

### Modified Capabilities

- `loop-watch`: `coding-loop/FR-741` and `FR-742`, the watch keeps the checkout's deps and build current before it starts commands.

## Decisions

Each answer below is the orchestrator's pick under the person's standing grant 13, 2026-11-22.

- **A failed deps fetch lets commands run on and names the failure.** The watch keeps one `deps:` item with the end of the fetch's output, `status` names it, and the commands it starts run with `--no-deps-check` on the deps the checkout has, as the operator did by hand on dev1; the next tick tries the fetch again.

## Metric

- Deliveries of one checkout that waited on its build lock on dev1 on 2026-11-22: all of them, one at a time (MEASURED 2026-11-22). Target 0 waits on the build lock when the build is current.
- Loop commands that needed `--no-deps-check` after a move: every one in the product checkout on 2026-11-22. Target 0 after one tick.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Watch.tick/2` (the deps and build step before starts), `Lagrange.Loop.Pin` (`deps_get/1` and the stamp, the restart), `Lagrange.Loop.BuildLock` (the holder line), the `deliver` command's start, `mix lagrange.loop setup` (the stamp).
- `lagrange_host`: `loop_host/tasks/repo.yml`'s setup step writes the same stamp.
