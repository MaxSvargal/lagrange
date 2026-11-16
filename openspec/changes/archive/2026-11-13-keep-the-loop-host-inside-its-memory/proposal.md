## Why

On 2026-11-12 at 18:39 the loop host (16 cores, 32 GB, no swap) ran out of
memory and the kernel OOM-killed 20 systemd user units at once: both watches
(`lagrange-loop-lagrange`, `lagrange-loop-resher`) and every run unit. The
RESHER watch alone peaked at 2.5 GB because the staging prepush runs inside
its unit.

Three causes, each in code:

- **The turn limit follows cores and is per watch.** `mix lagrange.loop
  limits` reported turns 16, the default of one per core. The limit is read
  from the watch's own store (`limits.ex:13`) and applied to that watch's
  live loops only (`watch.ex:82`, `watch.ex:253`), so two watches on one
  host can start 32 runs. The host profile is host-wide (`host_profile.ex:9`,
  the CLI account pool every loop reading it shares) yet carries no turn
  limit and no memory.
- **Run units share a slice with the watches and have no memory limit.**
  `systemd-run --user --unit NAME --collect` places a run in `app.slice`
  with no `--slice` and no `-p MemoryMax` (`watch.ex:898-905`). The loop_host
  role caps `app.slice` as a whole at `MemoryHigh 50%` and `MemoryMax 60%`
  (`app.slice-10-lagrange.conf.j2:5-6`, defaults `main.yml:58-59`), which
  holds the watches too, and the OOM killer chose among all of them.
  `prepush.slice` is the only slice with its own caps
  (`prepush.slice.j2:8-9`).
- **A killed watch leaves no trace.** `Status.health_metrics/3` reads only
  `base_red`, `base_green`, `orphaned`, `intervention` and `finish_parked`
  events (`status.ex:75`); nothing records that a unit was OOM-killed.

## What Changes

- **Turns follow memory and are one host limit** (`coding-loop/FR-321`). With
  no limit set, the default is the smaller of the online cores and the
  memory runs may hold (the `MemoryMax` of `lagrange-runs.slice`, else the
  host's memory) divided by a per-run budget (`run_memory`, default 2 GB). The
  limit counts the live run units of every watch on the host, read from the
  user manager, not one watch's store.
- **Runs and gates live in a slice the role sizes** (`deployment/FR-349`).
  The `loop_host` role writes `lagrange-runs.slice` with `MemoryHigh` and
  `MemoryMax` below `app.slice`'s, and run units are started in it
  (`--slice`). The staging `prepush` leaves the watch's unit: the watch runs
  it in its own scope unit in the same slice. Pressure then throttles or
  kills a run, never a watch. Converge is idempotent.
- **An OOM kill is recorded** (`coding-loop/FR-322`). A watch that finds its
  own unit, or a run unit, ended by the OOM killer (`oom-kill` result, or the
  manager's line in the unit's journal) opens one inbox item for the
  orchestrator per unit and records one `oom_killed` event per kill;
  `health_metrics` counts it per day and a day with one is not `unattended`.

## Non-Goals

- Adding swap.
- A `MemoryLow` guarantee for the watch units: it protects only when every
  ancestor slice sets one, which the user manager's own slices do not.
- Moving the scratch worktree's preparation before a staging grade out of
  the watch unit: it is the `deps.get` and `compile` of one checkout.

## Capabilities

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-321` and `coding-loop/FR-322`.
- `deployment`: adds `deployment/FR-349`.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Limits`, `Watch` (`room/1`,
  the `systemd-run` call, the OOM record), `HostProfile` (a `run_memory`
  key), `Gate` (a `:scope` unit), `Staging`, `Status.health_metrics/3`,
  the `limits` and `metrics` commands; apps lagrange_loop and lagrange_host.
- `packages/lagrange_host`: `roles/loop_host/tasks/slices.yml`, a new
  `lagrange-runs.slice.j2` beside `prepush.slice.j2`, `defaults/main.yml`.
- Overlaps `budget-each-loops-machine-share` (per-tenant share, approved);
  this change adds the per-run slice and the host-wide count.
- Ids `coding-loop/FR-321`, `coding-loop/FR-322` and `deployment/FR-349` were
  reserved with `mix gatehouse.openspec.id_next` (`deployment/FR-350` was
  reserved by mistake and is unused).

## Consumers

- RESHER: through `packages/lagrange_loop/lib/lagrange/loop/watch.ex`, a host
  with two watches starts at most the memory-derived count of runs.
  Cost: fewer parallel runs on a small host.
  Escape hatch: `mix lagrange.loop limits --turns N` sets the limit by hand.
- Axonn, Reelsberry: the same.
  Cost: as for RESHER.
  Escape hatch: as for RESHER.

## Evidence

- 2026-11-12 18:39: the kernel OOM-killed 20 user units on the 32 GB, no-swap
  loop host, both watches included; the RESHER watch peaked at 2.5 GB.
