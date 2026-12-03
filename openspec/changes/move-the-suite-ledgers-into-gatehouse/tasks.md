## 1. Sort

- [ ] 1.1 {person: person/001-classify-axonns-suite-rows.md} On a machine with the Axonn source at `0b9ecfdd9`, read Axonn's `ops/lib/product_tests.ex` and the `judge_lanes` and `lock_audit` parts of `ops/lib/gates/runs.ex`, and record in this change's `design.md` which rows are generic (`SuiteChecks` or this change's tools) and which stay. Verify by the table. Oracle: a row that names `apps/axonn`, `AxonnWeb` or a journey glob only through a path that could be config is classed generic. {no-behavior: classification}

## 2. Gatehouse

- [ ] 2.1 Write from `testing/FR-1199` (Axonn's `Ops.MergeCheck` at `axonn@0b9ecfdd9:ops/lib/merge_check.ex` is the reference where available). Write `testing/FR-1199/S1`, `S2` and `S3` in `packages/gatehouse/test/gatehouse/merge_check_test.exs` over a fixture repository with a merge; move `Ops.MergeCheck` as the `merge_check` step with design D2's keys. Verify the three scenarios. Oracle: S2 fails when a line replacing an edited base line counts as a drop.
- [ ] 2.2 Write from `testing/FR-1200` (Axonn's `Ops.MainFailures` at `axonn@0b9ecfdd9:ops/lib/main_failures.ex` is the reference where available). Write `testing/FR-1200/S1`, `S2` and `S3` in `packages/gatehouse/test/gatehouse/tests/main_failures_test.exs`; move `Ops.MainFailures` and `judge_lanes` into `Gatehouse.Tests.MainFailures`, read by the lane judge. Verify the three. Oracle: S3 passes silently when stale rows are not named.
- [ ] 2.3 Write from `testing/FR-1201` (Axonn's `Ops.GoldenRepair` at `axonn@0b9ecfdd9:ops/lib/golden_repair.ex` is the reference where available). Write `testing/FR-1201/S1` and `S2` in `packages/gatehouse/test/gatehouse/tests/golden_repair_test.exs`; move `Ops.GoldenRepair` into `Gatehouse.Tests.Golden` with `mix gatehouse.golden.repair`. Verify both. Oracle: S2 rewrites the set when a non-volatile path is treated as volatile.
- [ ] 2.4 Write from `testing/FR-1203` (Axonn's `Ops.Escrow` at `axonn@0b9ecfdd9:ops/lib/escrow.ex` is the reference where available). Write `testing/FR-1203/S1` and `S2` in `packages/gatehouse/test/gatehouse/escrow_step_test.exs`; move `Ops.Escrow` as the `escrow` step (design D3) and add it and `merge_check` to the preset's prepush. Verify both and `preset_test.exs`. Oracle: S1's output holds the plaintext value when the finding prints it.
- [ ] 2.5 Add the generic `SuiteChecks` rows task 1.1 classified, each with a negative fixture. Verify each row's fixture. Oracle: each fixture passes with its row removed.

## 3. Test kit

- [ ] 3.1 Write from `testing/FR-1202` (Axonn's `Ops.MigrationLayers` at `axonn@0b9ecfdd9:ops/lib/migration_layers.ex` is the reference where available). Write `testing/FR-1202/S1` and `S2` in `packages/lagrange_test_kit/test/lagrange_test_kit/migration_layers_test.exs` with a fixture resource per layer; move the classifier and `edges/2` to `LagrangeTestKit.MigrationLayers`, reading package layers from the framework's `ops/layers.exs` and the rest from config. Verify both, and that no moved line names a product (`testing/FR-1136/S2`). Oracle: S1 passes when a table's owner is taken from the migration's directory instead of its resource.
- [ ] 3.2 Write from design.md's `generated_deps.ex` row (Axonn's `Ops.GeneratedDeps` at `axonn@0b9ecfdd9:ops/lib/generated_deps.ex` is the reference where available). Have `LagrangeTestKit.Lanes.prepare/2` fill the generated-app cache for lanes the tier registry marks as generating apps, with the app dir from config. Verify Lagrange's lanes and `lanes_test.exs`. Oracle: a lane with a generated-app tier starts with an empty cache when the prepare step is dropped.

## 4. Products (after the pin)

- [ ] 4.1 Axonn: take the pin, set design D2's keys to its current paths, enable the steps through the preset, delete `ops/lib/{merge_check,main_failures,golden_repair,tier_lanes,migration_layers,escrow,generated_deps,package_tests}.ex`, the moved rows of `product_tests.ex`, `judge_lanes` and the `merge_check` step in `gates.ex`, and move their tests' fixtures out. Verify `mix precommit` and `mix prepush` in Axonn, and that the `escrow` step runs on a change under `ops/secrets/`. Oracle: `git grep -n 'Ops.MergeCheck\|Ops.MainFailures\|Ops.Escrow' -- ops` is empty.
- [ ] 4.2 Reelsberry: take the pin. Verify `mix precommit`; the new steps pass on empty ledgers.

## 5. Gates

- [ ] 5.1 `mix precommit`, the gatehouse and lagrange_test_kit suites, and `mix openspec.check` are green. {no-behavior: gate runs}
