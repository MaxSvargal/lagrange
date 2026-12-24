## 1. The writers name the preset

- [ ] 1.1 Rewrite `verification/FR-066/S2` in `packages/lagrange_gen/test/lagrange_gen/generated_app_gates_test.exs` first so that it expands the base config through `Gatehouse.Gates` and expects the preset's steps followed by the generator's three. It goes red against the hand-written list. Then change `packages/lagrange_gen/priv/base/.gatehouse.exs` as design D1 shows, and refresh the goldens with the golden writer. Verify S1 to S3 and the golden tests. Oracle: dropping `preset:` or one generator check fails S2. {tier: standard}
- [ ] 1.2 Write `verification/FR-066/S4` in `packages/lagrange_gen/test/mix/lagrange_gen_install_test.exs`, then change `@gatehouse_exs` to name the preset and keep `:usage_rules`. Verify S4 and `verification/FR-990/S5`. Oracle: a hand-written list fails S4; an existing `.gatehouse.exs` that gets rewritten fails the unchanged-file case. {tier: standard}
- [ ] 1.3 Write `verification/FR-066/S5` in `packages/lagrange_kernel/test/mix/tasks/lagrange_kernel_install_test.exs`, then make `lagrange_kernel.install` create `.gatehouse.exs` with `[gates: [preset: :product]]` when it is absent. Verify S5. Oracle: overwriting an existing file, or writing none, fails S5. {tier: standard}

## 2. A fresh product passes its first precommit

- [ ] 2.1 Write `testing/FR-1185/S1` in `ops/test/starter_tiers_test.exs` at the tier the starter already runs in, then extend `Ops.Starter.check/1` to run `mix precommit` once in the generated product. For each preset step that is red there, fix the template or add a `skip:` entry with a reason that names the change it waits for (design D2). Verify S1 and record the added seconds under the task. Oracle: a template that fails `text` or `doc_links` makes S1 red. {tier: standard}
- [ ] 2.2 Write `testing/FR-1185/S2` in `packages/gatehouse/test/gatehouse/preset_test.exs`, covering a written config with one skip. Verify that the brief prints the step and its reason. Oracle: a skip without a reason fails `testing/FR-1132/S2`, and a skip the brief drops fails S2. {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate write-the-product-preset-into-the-scaffold --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
