## Why

A heavy run refuses to start when the Docker VM's free disk is under the
floor, 3 GB by default (`packages/gatehouse/lib/gatehouse/heavy_run/docker_disk.ex:20-26`,
`packages/gatehouse/lib/gatehouse/heavy_run/docker_disk.ex:44-50`, `testing/FR-945`).
The check runs when a run takes its seat and before each turn
(`packages/gatehouse/lib/gatehouse/heavy_run.ex:49`, `packages/gatehouse/lib/gatehouse/heavy_run.ex:74`,
`packages/gatehouse/lib/gatehouse/heavy_run.ex:80`) and when the queue admits a run
(`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:1015`). It never reclaims
anything: the message names `docker system df` and stops.

MEASURED 2026-11-23 on the Mac workstation: `mix prepush` refused with
`heavy run: the Docker VM has 46 MB free, below the 3 GB floor`.
`docker system df` showed a build cache of 10.99 GB, 8.4 GB of it
reclaimable; `docker builder prune -f` freed 8.4 GB and the VM then had
7.2 GB free. The repair was one safe command a person typed by hand.

The approved change `heal-gate-environment` already plans a reclaim before
the refusal (`testing/FR-1377`,
`openspec/changes/archive/2026-12-29-heal-gate-environment/specs/gates/spec.md:3-12`), but its tasks
are not done (`openspec/changes/archive/2026-12-29-heal-gate-environment/tasks.md:7-8`), so the
same refusal came back. Its text also leaves two things open that this
measurement shows:

- It runs `docker container prune -f` together with the cache and image
  prunes. A stopped container can be a lane's test database container that
  the next run restarts; here the build cache alone freed more than twice
  the floor, so removing stopped containers was never needed.
- After the reclaim it refuses with the plain text of `testing/FR-945/S1`
  (`openspec/changes/archive/2026-12-29-heal-gate-environment/specs/gates/spec.md:19-22`), which does not
  say what was freed, so a person cannot tell whether the reclaim ran or
  what is left to clean.

## What Changes

- **`testing/FR-1517`: the reclaim of `testing/FR-1377` prunes the build
  cache first, stops at the floor and names what it freed.** Below the
  floor the run prunes the build cache and dangling images, reads the free
  disk again, and prunes stopped containers only if it is still below. It
  never prunes volumes, never runs `system prune` or a prune with `--all`,
  and never names a container or an image, so a running container's image
  is never removed. The run line and the refusal both name the space each
  command freed, read from the command's own report; a command that fails
  is named `unknown` and the free-disk readings decide.
- Build `testing/FR-1377` together with this requirement: task 2.1 of
  `heal-gate-environment` and task 1.1 here touch the same function, so
  they are one task in the lane that takes either.

## Non-Goals

- The per-tree tagged images tier: approved
  `reclaim-regenerable-docker-images-before-the-floor-refuses`
  (`testing/FR-1531`, `testing/FR-1503`), which runs after this pass and is
  off with `docker_reclaim: false` as before.
- Volumes, tagged images, `docker system prune`, growing the Docker VM disk.
- The floor's default and the probe (`testing/FR-945`).
- A new setting: `heavy_run: [docker_reclaim: false]` of `testing/FR-1377`
  still turns the whole pass off.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1517` (added). It narrows the order and the
  messages of `testing/FR-1377` without changing its switch or its floor.

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run/docker_disk.ex`: the reclaim
  pass of `testing/FR-1377` with the order, the early stop, the parsed
  sizes and the refusal text of this change.
- `packages/gatehouse/test/gatehouse/docker_reclaim_order_test.exs` (new).
- `packages/gatehouse/CHANGELOG.md`, `packages/gatehouse/usage-rules.md`:
  one line each beside `docker_free_floor`.

## Consumers

- RESHER, whose `mix prepush` was refused on the workstation seat (the
  measured case). Cost: none. Escape hatch: `heavy_run: [docker_reclaim: false]`.
- Axonn, whose `.gatehouse.exs` runs `mix prepush` under the same floor on
  the owner's Mac. Cost: none. Same escape hatch.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Heavy runs refused on the Docker floor while the build cache alone would lift it | 1 on 2026-11-23 (MEASURED) | 0 |
| Stopped containers removed when the cache and dangling images were enough | all of them under `testing/FR-1377` as written | 0 |
| Refusals after a reclaim that name what it freed | 0 | every one |
