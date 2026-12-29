## 1. The image ceilings are checked against the disk

- [x] 1.1 Write `deployment/FR-2230/S1` and `S2` first in `packages/lagrange_host/test/storage_image_ceilings_test.exs`; red with no task file. Then add `image_ceilings.yml` to the storage role (`lagrange_image_floor_gb`, `lagrange_ceiling_images`, `lagrange_ceiling_probe`) and include it from `builder_storage/tasks/main.yml` before the loop with `lagrange_images`.
  Verify: `cd packages/lagrange_host && mix test test/storage_image_ceilings_test.exs --include local_play` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/storage/tasks/image_ceilings.yml -- counted each ceiling whole instead of less its present size; deployment/FR-2230/S2 and the partial case of S1 went red, green again once restored.
  Caught-by: packages/lagrange_host/test/storage_image_ceilings_test.exs -- deployment/FR-2230/S1 and S2

## 2. A build writes on volumes of fixed size

- [x] 2.1 Write `deployment/FR-2231/S1`, `S2`, `S3` first in `packages/lagrange_host/test/ci_volumes_test.exs`; red with no volumes. Then add `lagrange_ci_volumes`, `lagrange_ci_volume_gb`, the `lagrange-ci-volume` helper (`park`, `fill`) and `volumes.yml` to the `ci` role, which checks the ceilings, parks, mounts through the storage role's `image.yml` and fills.
  Verify: `cd packages/lagrange_host && mix test test/ci_volumes_test.exs test/host_plays_test.exs --include local_play` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/ci/files/lagrange-ci-volume -- made a failed move of an entry not set the failure flag, and in ci/defaults/main.yml fixed size_gb instead of lagrange_ci_volume_gb; deployment/FR-2231/S3 and S1 went red, green again once restored.
  Caught-by: packages/lagrange_host/test/ci_volumes_test.exs -- deployment/FR-2231/S3 and S1

## 3. A converge prunes

- [x] 3.1 Write `deployment/FR-2232/S1` first in `packages/lagrange_host/test/ci_prune_test.exs`; red with no task. Then add `prune.yml` to the `ci` role and import it from `main.yml`.
  Verify: `cd packages/lagrange_host && mix test test/ci_prune_test.exs --include local_play` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/ci/tasks/prune.yml -- ran the gc whatever the checkout held, and pointed LAGRANGE_ROOT at another directory; both cases of deployment/FR-2232/S1 went red, green again once restored.
  Caught-by: packages/lagrange_host/test/ci_prune_test.exs -- deployment/FR-2232/S1

## 4. The host task

- [x] 4.1 {needs: host axonn-prod} Apply the host steps below; this change applies none of them. {no-behavior: host steps} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

  Steps, in order:
  1. Bump the Lagrange pin of Axonn to this change's commit and push main to the `ci` mirror (`deploy-from-the-ci-mirror`).
  2. With no deploy and no CI job running (`systemctl is-active gitlab-runner`, `ls /run/axonn-deploy`), converge prod: `mix host.converge --host axonn-prod --tags builder_storage,ci_volumes,ci_prune`. It refuses, naming the added ceiling, the free space and the floor, when a new image would not fit.
  3. Check: `findmnt /opt/axonn/build` and `findmnt /home/axonn-ci/builds` show loop devices of 10 GB, `df -h /` shows the space the parked files held, `ls /opt/axonn/build.parked` fails, and `ls /opt/axonn/releases /opt/axonn/deployed` hold only the current, previous, previous-2 and slot releases.
  4. If step 2 refused for the images that exist, nothing was changed: free space, or set `lagrange_image_floor_gb` lower in the inventory with the owner's word.

## 5. Gates

- [x] 5.1 Run `mix precommit`, `openspec validate bound-check-and-build-disk-on-product-hosts --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. {no-behavior: gate runs} {tier: standard}
  Verify: each exits 0.
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
