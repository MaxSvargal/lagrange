## 1. Lanes (`testing/FR-1459`)

- [ ] 1.1 Write `testing/FR-1459/S1` to `S3` first in `packages/lagrange_test_kit/test/lagrange_test_kit/contract_lanes_test.exs` over a fixture `openspec/changes` tree; red while `LagrangeTestKit.Lanes` builds tier lanes only. Then add the contract lane source (design D1) and a default property row read from Axonn's `ops/lib/lanes.ex` `named_lanes("properties", _)`. Verify S1 to S3 and the existing `Lanes` tests. Oracle: S1 passes when the fixture filter is dropped. {tokens: 30000} {tier: standard}

## 2. Names (`testing/FR-1460`)

- [ ] 2.1 Write `testing/FR-1460/S1` and `S2` first in `packages/gatehouse/test/mix/tasks/gatehouse_install_project_test.exs` (split by `split-the-last-long-pole-test-files`, SCR-001); red while no rename table exists. Then add the table to `gatehouse_openspec` and the alias writing to `mix gatehouse.install` (design D2). Verify S1, S2 and the installer's tests. Oracle: S2 passes when the installer checks only the alias list, not loaded modules. {tokens: 25000} {tier: standard}
- [ ] 2.2 Compare Axonn's `openspec.ash.verify` (1,661 lines) and `openspec.ash.sync` with the pin's `gatehouse.openspec.ash_verify` and `ash_sync` on every open Axonn change, and record each difference in output in this change's `design.md` with the side that is right. Verify the table lists every open change with a contract. {no-behavior: a recorded comparison} {tokens: 25000} {tier: standard}

## 3. Side by side

- [ ] 3.1 After 1.1, run Axonn's current gate and a `preset: :product` copy of its `.gatehouse.exs` (with `steps: [add: ...]` for its product steps) on five commits: two green and three with a known red step. Record every step whose verdict differs, with its cause, in `design.md`. Verify the table has five rows per gate and each difference names a fix or a skip reason. {no-behavior: a recorded comparison} {tokens: 40000} {tier: standard}

## 4. Products (after the pin moves past 1.1 and 2.1)

- [ ] 4.1 Reelsberry: replace its hand-listed steps with `preset: :product` plus its own steps, with a skip and reason for each red preset step. Verify `mix precommit` exits 0 and `mix gatehouse.brief --gates` lists each skip. {no-behavior: product adoption graded by FR-1132} {tokens: 20000} {tier: standard}
- [ ] 4.2 After 2.2 and 3.1, Axonn: carry out `ship-a-product-gate-preset` task 7.1 with 3.1's skips, delete `ops/lib/{gates,diff_scope,layers,reference_layers,package_tests,test_put_env}.ex`, `ops/lib/gates/runs.ex`, `ops/lib/gates/source_rules/core.ex`, the lane logic of `ops/lib/lanes.ex`, their tests, `ops/baselines/effects_check.tsv` and `hand_made_test_lines.tsv`, and the `apps/*/dev/mix_tasks` copies that 2.2 found equal, then run `mix gatehouse.install`. Verify `mix precommit` exits 0, `mix openspec.ash.sync --check` runs the shipped task, and `wc -l ops/lib/**/*.ex` is recorded in this change. {no-behavior: product adoption graded by FR-1132, FR-1459 and FR-1460} {tokens: 60000} {tier: standard}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate finish-the-product-gate-preset-in-axonn --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 15000} {tier: standard}
