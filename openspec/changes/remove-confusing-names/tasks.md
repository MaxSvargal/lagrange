## 1. Small removals

- [ ] 1.1 Remove `lagrange_fonts` and rename `LagrangeFonts.*` to `LagrangeSite.Fonts.*`; verify `mix prepush`, and that `ops/layers.exs` and `codemap.md` hold no entry.

## 2. Rename step and platform package

- [ ] 2.1 Add `rename_package`; verify `platform/FR-096/S1` and `S2`.
- [ ] 2.2 Move the tenancy export tests to `lagrange_storage/test`, then remove `lagrange_platform` from `ops/layers.exs:46`, `package_tests.ex:16`, `test_put_env.ex:27`, `boundary_opt_outs.tsv:15`, `codemap.md:31` and `test_with_platform.exs:3`, and update `platform/FR-008`; verify `mix prepush`; oracle: the tests that moved still run and pass.
- [ ] 2.3 Add the upgrader row, and record why the `:lagrange_platform` atom stays; verify on a copy of Reelsberry.

## 3. Namespaces and deploy

- [ ] 3.1 Add the namespace gate with its list, and move `LagrangeMedia` and `Lagrange.Platform.Ports.*`; verify `platform/FR-095/S1` and `S2`, and the model access suite.
- [ ] 3.2 Rename `lagrange_host` to `lagrange_deploy` by script, and keep the `host.*` task names; verify `mix prepush` and `mix host.deploy --dry-run`; oracle: `grep lagrange_host` outside archives finds only `old_names.tsv` rows.

## 4. Tasks

- [ ] 4.1 Rename the outliers with deprecated forwards, and remove `lagrange.install`; verify each old name prints the new one and runs.
- [ ] 4.2 Add `mix lagrange`; verify `platform/FR-097/S1`.

## 5. Products

- [ ] 5.1 Take the pin in Reelsberry, then Axonn; verify `mix prepush` in each and one deploy dry run. Axonn's production deploy waits for its owner's go-ahead.
- [ ] 5.2 Rename the dev object store's `axonn-test-assets`, `GKaxonndev`, `axonndevsecretkey` and `axonn-dev-admin-token` in `packages/lagrange_test_kit/lib/lagrange_test_kit/bucket.ex:13,47,49,50` and `packages/lagrange_storage/config/storage.exs:9,11,12`, in the same step as the seed that creates them, which lives in Axonn's `docker/compose.platform.yml`, `config/dev.exs`, `config/test.exs` and its running `axonn-dev-garage` container; verify the storage suite against the reseeded store; oracle: `ops/baselines/old_names.tsv` loses the rows of both files for these names, and the `axonn` alternative of `bucket.ex:14` stays with its window row.
