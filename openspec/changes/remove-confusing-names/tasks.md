## 1. Small removals

- [ ] 1.1 Rename `LagrangeFonts.*` to `LagrangeSite.Fonts.*`; the package itself goes in `expire-compat-packages-in-one-change` task 3.3, which this change waits for. Verify `mix prepush`, and that `ops/layers.exs` and `codemap.md` hold no entry.

## 2. Rename step and platform package

- [ ] 2.1 Add `rename_package`; verify `platform/FR-096/S1` and `S2`.
- [ ] 2.2 Rebase on `main` after `expire-compat-packages-in-one-change` archives; it deletes `packages/lagrange_platform` and its rows (its task 3.3) and modifies `platform/FR-008`. Move the tenancy export tests to `lagrange_storage/test` if they are not already there, then remove each `lagrange_platform` reference that is left in `ops/layers.exs`, `package_tests.ex`, `test_put_env.ex`, `boundary_opt_outs.tsv`, `codemap.md` and `test_with_platform.exs`. If `platform/FR-008` still needs a change, write it as a MODIFIED delta whose text starts from the archived requirement in `openspec/specs/platform/spec.md`, never from this change's older copy. Verify `mix prepush` and `openspec validate remove-confusing-names --strict`; oracle: the tests that moved still run and pass, and `git grep -n 'lagrange_platform'` outside `openspec/` finds only `old_names.tsv` rows.
- [ ] 2.3 Add the upgrader row, and record why the `:lagrange_platform` atom stays; verify on a copy of Reelsberry.

## 3. Namespaces and deploy

- [ ] 3.1 Add the namespace gate with its list, and move `LagrangeMedia` and `Lagrange.Platform.Ports.*`; verify `platform/FR-095/S1` and `S2`, and the model access suite.
- [ ] 3.2 Rename `lagrange_host` to `lagrange_deploy` by script, and keep the `host.*` task names; verify `mix prepush` and `mix host.deploy --dry-run`; oracle: `grep lagrange_host` outside archives finds only `old_names.tsv` rows.
- [ ] 3.3 Move `LagrangeWeb.Journey*` and `LagrangeWeb.Surface.Test*` in `packages/lagrange_test_kit_web/lib` to `LagrangeTestKitWeb.*`, with an upgrader row; verify `platform/FR-095/S3` red before the move and green after, and the package suite; oracle: putting `LagrangeWeb` on the exception list for this package passes S3, so the list stays keyed by package. {tier: standard}
- [ ] 3.4 Rename the kernel's `Lagrange.Host` to `Lagrange.ProcessUser`, with its callers `lagrange_hosting/lib/lagrange/hosting/image_user.ex` and `lagrange_storage/lib/lagrange/storage/workspace/session.ex` and an upgrader row; verify the kernel, hosting and storage suites; oracle: `git grep -nw 'Lagrange.Host'` outside archives and `old_names.tsv` finds nothing.

## 4. Tasks

- [ ] 4.1 Rename the outliers with deprecated forwards, and remove `lagrange.install`; verify each old name prints the new one and runs.
- [ ] 4.2 Add `mix lagrange`; verify `platform/FR-097/S1`.

## 5. Products

- [ ] 5.1 Take the pin in Reelsberry, then Axonn; verify `mix prepush` in each and one deploy dry run. Axonn's production deploy waits for its owner's go-ahead.
- [ ] 5.2 Rename the dev object store's `axonn-test-assets`, `GKaxonndev`, `axonndevsecretkey` and `axonn-dev-admin-token` in `packages/lagrange_test_kit/lib/lagrange_test_kit/bucket.ex:13,47,49,50` and `packages/lagrange_storage/config/storage.exs:9,11,12`, in the same step as the seed that creates them, which lives in Axonn's `docker/compose.platform.yml`, `config/dev.exs`, `config/test.exs` and its running `axonn-dev-garage` container; verify the storage suite against the reseeded store; oracle: `ops/baselines/old_names.tsv` loses the rows of both files for these names, and the `axonn` alternative of `bucket.ex:14` stays with its window row.
