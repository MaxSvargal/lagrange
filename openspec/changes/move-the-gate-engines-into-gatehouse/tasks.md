## 1. Scheduler and guard

- [ ] 1.1 Write `testing/FR-1193/S1` and `S2` in `packages/gatehouse/test/gatehouse/gates_classes_test.exs` over a fixture gate with no gate module; red on the branch point. Then move `Ops.Gates.Guard` into `Gatehouse.Gates` (design D1); classes come from each check's declaration (`verification/FR-1315`). Verify both scenarios and `ops/test/gates` green. Oracle: S1 fails when every step defaults to `:writes`.

## 2. Layers

- [ ] 2.1 Write `testing/FR-1206/S1` and `S2` in `packages/gatehouse/test/gatehouse/layers_test.exs` with a fixture product depending on a fixture framework by path. Move `ops/lib/layers.ex` and `mix ops.layers` to `Gatehouse.Layers` and `mix gatehouse.layers`, merging Axonn's upstream reading with Lagrange's `reaches:` (design D2). Lagrange's gate calls the new task. Verify both scenarios and `mix gatehouse.layers check` on Lagrange. Oracle: S1 fails when the framework's declaration is not read.
- [ ] 2.2 Write `testing/FR-1195/S1` and `S2` in `packages/gatehouse/test/gatehouse/reference_layers_test.exs`. Move `ops/lib/reference_layers.ex` and its task to gatehouse with `graph: [framework_roots:, product_root:]` (design D3); add the module to the shipped-rule no-product-name test. Verify both scenarios. Oracle: restoring `~w(Axonn Lagrange)` fails the no-product-name test, and S1 fails when an unlisted framework module returns nil.

## 3. Lanes

- [ ] 3.1 Write `testing/FR-1196/S1` and `S2` in `packages/lagrange_test_kit/test/lagrange_test_kit/lanes_test.exs`; make a tier without `inputs:` key on its closure with a warning (design D4). Verify both. Oracle: S2 raises on the branch point.
- [ ] 3.2 Write `testing/FR-1198/S1` and `S2` in `packages/lagrange_test_kit/test/lagrange_test_kit/serial_lanes_test.exs` with an injected `docker_info`; move Axonn's partition folding and `docker_memory/2` under `tests: [serial:]` (design D5). Verify both. Oracle: S1 yields four partitions when memory is ignored.

## 4. Answers and diff rows

- [ ] 4.1 Write `testing/FR-1197/S1` in `packages/lagrange_engine/test/lagrange/engine/gate_answers_upstream_test.exs`; give `GateAnswers.main/3` upstream roots, and add the `gate_answers` and `gettext` rows to `Gatehouse.Planner.Diff` with roots from config. Verify S1 and `planner/diff_test.exs`. Oracle: S1 fails without the upstream index.
- [ ] 4.2 Move `Ops.TestPutEnv` and its check into `gatehouse` as the built-in step `test_put_env`, its `@os_env_sites` and application atoms read from `.gatehouse.exs` `test_put_env: [os_env_sites:, apps:]` (design table, row `test_put_env.ex`), and `Ops.GateAnswers.Check` into `lagrange_test_kit` beside `GateAnswers.main/3`; add both to the shipped-rule no-product-name test. Verify Lagrange's `test_put_env` and `gate_answers` steps report as before, and `testing/FR-1136/S2`. Oracle: putting `:axonn` back among the shipped atoms fails `FR-1136/S2`.
- [ ] 4.3 Delete Lagrange's `ops/lib/{layers,reference_layers,test_put_env,checks}.ex` and `ops/lib/mix/tasks/ops.{layers,reference_layers}.ex` once their callers use gatehouse; drop `Axonn*` from `ops/lib/package_tests.ex` `@app_ref`. Verify `mix prepush` in Lagrange. {no-behavior: deletion of code whose behaviour moved in 2.1, 2.2 and 4.2}

## 5. Products (after the pin)

- [ ] 5.1 Axonn, after `move-the-suite-ledgers-into-gatehouse` task 4.1 has landed: take the pin, switch to `preset: :product` with a reason per red step, keep a gate module listing only product steps, set `graph:` roots and `tests: [serial: [split: :machine_global, …]]`, add `inputs:` to its gate tiers, delete the framework rows of `ops/layers.exs`, and delete `ops/lib/{gates/runs,diff_scope,layers,reference_layers,test_put_env,checks,package_tests,gates/source_rules,gates/source_rules/core}.ex`, `ops/lib/mix/tasks/ops.*` and the engine parts of `gates.ex` and `lanes.ex`. Verify `mix precommit`, `mix prepush` and `mix gatehouse.brief --gates` in Axonn, and that `git ls-files ops/lib | wc -l` drops by at least the files listed. Oracle: the brief lists `text`, `readonly`, `registries` and `deprecations` as running or skipped with a reason.
- [ ] 5.2 Reelsberry: set `graph:` roots. Verify `mix precommit` and `mix gatehouse.layers check`.

## 6. Gates

- [ ] 6.1 `mix precommit`, the gatehouse, lagrange_test_kit and lagrange_engine suites, and `mix openspec.check` are green. {no-behavior: gate runs}
