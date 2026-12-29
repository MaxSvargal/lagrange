## Why

Bumping Axonn's pin to Lagrange `9feae4a74` on 2026-11-19 hit two failures
that a person had to diagnose and repair by hand:

- **`mix lagrange.upgrade` refused a ref that is the remote's `main`.** The
  parent run hands off to the new version's task with the redirect that
  points the pin's URL at the local checkout (`GIT_CONFIG_COUNT`, built in
  `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:677`). The
  child's pushed-ref check (`platform/FR-272`) then ran `git ls-remote`
  through that redirect, listed `deps/lagrange`'s branches instead of
  GitHub's, and refused `9feae4a74` as "on no branch or tag". The bump was
  done by hand. The fix is already on Lagrange `main` as `d21aba33d`
  (`tips!/2` unsets `GIT_CONFIG_COUNT`); it has no scenario that would
  catch the regression.
- **A full Docker VM stopped `mix prepush` and waited for a person.** The
  heavy run refused at 1.9 GB free under the 3 GB floor
  (`packages/gatehouse/lib/gatehouse/heavy_run/docker_disk.ex:44`). 6.9 GB
  of it was build cache that `docker builder prune -f` freed in seconds,
  with nothing in use touched. The refusal names `docker system df` and
  stops; the repair is mechanical and safe.

## What Changes

- The pushed-ref check of `mix lagrange.upgrade` reads the pin's URL with
  any inherited `GIT_CONFIG_*` redirect cleared, so a handed-off run sees
  the same remote the parent saw.
- Below the Docker VM floor, the heavy run first reclaims what no
  container uses (stopped containers, the build cache, dangling images),
  prints what it freed, reads the free disk again and refuses only when it
  is still below the floor. Volumes and tagged images are never removed.
  `heavy_run: [docker_reclaim: false]` keeps the old refusal.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: `platform/FR-278`, the pushed-ref check reads the remote
  whatever git configuration the task inherits.
- `gates`: `testing/FR-1377`, the heavy run reclaims unused Docker disk
  before it refuses.

## Non-Goals

- Pruning volumes or tagged images; they may hold a running test
  database or a base image a lane is about to use.
- Growing the Docker VM disk.
- Changing the floor's default.

## Impact

- `packages/lagrange_gen`: `Mix.Tasks.Lagrange.Upgrade` (`tips!/2`, done)
  and a scenario test.
- `packages/gatehouse`: `Gatehouse.HeavyRun.DockerDisk` gains a reclaim
  pass and a `:docker_reclaim` override for tests.

## Consumers

- Axonn: `mix.exs` pins Lagrange and is what `mix lagrange.upgrade` bumps,
  and `.gatehouse.exs` runs `mix prepush` under the heavy-run floor on the
  owner's Mac.
  Cost: none.
  Escape hatch: `heavy_run: [docker_reclaim: false]` in `.gatehouse.exs`.
- Reelsberry: `mix.exs` pins Lagrange the same way, and its
  `.gatehouse.exs` runs the same heavy run.
  Cost: none.
  Escape hatch: as Axonn's.
