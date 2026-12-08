## Why

The owner's rule, 2026-12-08: "Check runs on the prod server must not fill the disk beyond a quota." On `axonn-prod` the disk is 119 GB with 13 GB free. `/var/lib/axonn` holds sparse loop images (`tenants.img` 40 GB, `sandboxes.img` 20 GB, `snapshots.img` 20 GB) whose ceilings the storage role never compares with the free space. CI builds run in `axonn-build.slice` with no disk bound, `/opt/axonn/build` keeps every git pack, and `/opt/axonn/releases` and `/opt/axonn/deployed` grow because nothing calls `release.sh prune`. A disk that fills takes the platform with it (it did on 2026-12-06).

## Evidence

- `packages/lagrange_hosting/priv/ansible/roles/builder_storage/tasks/main.yml` looped over the image ceilings with no check of free space before this change.
- `packages/lagrange_host/priv/ansible/roles/ci/tasks/main.yml` set no bound on what a build writes, and no task called `release.sh prune`.

## What Changes

- The storage role gets `image_ceilings.yml`, which refuses a converge when the ceiling its images add exceeds the free space of the filesystem that holds them less a floor (`lagrange_image_floor_gb`, default 10). `builder_storage` runs it before its loop.
- The `ci` role puts what a build writes on loop images of fixed size: the build checkout (`lagrange_build_dir`) and the build account's runner `builds` directory (`lagrange_ci_volumes`, 10 GB each by default). A directory that already holds files has them parked, moved onto the image and the parking directory removed.
- Each converge runs `release.sh prune` over `releases` and `deployed`, which keeps the current release, `previous`, `previous-2` and every slot's release, and runs `git gc --prune=now` in the build checkout.

## Non-Goals

- The `gateway` role and the sizing of `tenants.img`, which another lane changes (branch `hotfix/ws-gateway-1208`).
- Shrinking an image that exists, and the 3.4 GB `observability_rollups` table.
- Bounding the CPU, memory or network of a build.

## Impact

- `packages/lagrange_host/priv/ansible/roles/storage`, `ci`, `accounts` (defaults only) and their tests.
- `packages/lagrange_hosting/priv/ansible/roles/builder_storage/tasks/main.yml` (one include).

## Consumers

- Axonn: `ops/ansible/inventory` for `axonn-prod` converges with `--tags builder_storage,ci_volumes,ci_prune`. The first converge parks and moves the build checkout, which a running deploy must not be using.
  Cost: two 10 GB sparse volumes for builds, a git gc and a release prune on each converge; no extra running process.
  Escape hatch: `lagrange_image_floor_gb: 0` lifts the refusal; `lagrange_ci_volumes: []` leaves the build directories as they are.
- Reelsberry: converges the same roles; its images are untouched when its free space allows.
