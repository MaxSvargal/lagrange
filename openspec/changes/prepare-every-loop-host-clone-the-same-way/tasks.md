## 1. One list (`testing/FR-1461`)

- [ ] 1.1 Write `testing/FR-1461/S1` to `S3` first in `packages/gatehouse/test/mix/tasks/gatehouse_prepare_test.exs` over a fixture umbrella with a stub `mix` runner; red while no `gatehouse.prepare` task exists. Then add `Gatehouse.Prepare` (`steps/1`, `signs/1` moved from `Lagrange.Loop.PrepareSigns`), the optional `prepare/1` callback on `Gatehouse.Config.Section` and `Mix.Tasks.Gatehouse.Prepare` (design D1). Verify S1 to S3 and `packages/gatehouse/test/gatehouse/config_test.exs`. Oracle: S2 fails when an empty declared list falls back to the shape rule. {tokens: 30000}
- [ ] 1.2 After 1.1, write `testing/FR-1461/S4` first in `packages/lagrange_loop/test/lagrange/loop/worktree_prepare_steps_test.exs`; red while `Worktree.prepare/2` reads `config[:prepare]` alone. Then implement `prepare/1` in `Lagrange.Loop.Config`, make `PrepareSigns.proposal/1` call `Gatehouse.Prepare.signs/1`, and pass `Gatehouse.Prepare.steps/1` as `:steps`. Verify S4, `coding-loop/FR-645/S1` and `S2`, and `prepare_signs_test.exs`. Oracle: S4 fails when the loop keeps its own copy of the shape rule. {tokens: 25000}
- [ ] 1.3 After 1.1, make `packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh` run `mix gatehouse.prepare` in place of its `compile` step, keeping the stamp and the background subshell. Verify the hook's existing tests and a fixture run whose log shows `gatehouse.prepare`. Oracle: the `testing/FR-1003` tests fail when the stamp no longer skips the step. {tokens: 15000}

## 2. Lane worktrees and the check (`testing/FR-1184`, `testing/FR-1462`)

- [ ] 2.1 Write `testing/FR-1184/S5` first in `packages/gatehouse_openspec/test/lane_new_test.exs`; red while `LaneNew.node_modules/3` reads `assets/` only. Then walk every tracked lockfile (design D4). Verify S1 to S5 and `worktree_test.exs`. Oracle: S5 fails when only the first lockfile is handled. {tokens: 20000}
- [ ] 2.2 Write `testing/FR-1462/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/warm_worktree_test.exs`; red while `Warm.check/2` knows two finding kinds. Then add the four kinds and their fixes, and make the session-start hook pass the findings on as context. Verify S1 to S4 and `testing/FR-1327/S1` and later. Oracle: S4 fails when `.env` is looked up in `DIR` instead of the main checkout. {tokens: 25000}

## 3. The host script (`deployment/FR-515`, `deployment/FR-516`)

- [ ] 3.1 After 1.1, write `deployment/FR-515/S1` to `S4` first in `packages/lagrange_host/test/loop_host_clone_prepare_test.exs` with the stub `mix`, `npm` and `lagrange-as` of `loop_host_lane_gate_warm_test.exs`; red while the scripts clean `node_modules` and fetch in dev. Then add `roles/loop_host/files/lagrange-clone-prepare` (design D2), install it from `tasks/checkouts.yml`, and call it from `lagrange-lane-gate` (`:475`, `:660-669`), `lagrange-prepush` (`:170-172`) and `lagrange-rehearse` (`:94-95`). Verify S1 to S4 and every `loop_host_lane_gate_*`, `loop_host_prepush_*` and `loop_host_rehearse_test.exs` module. Oracle: S1 fails when the clean drops `-e node_modules`; S3 fails when a failed `npm ci` stops the gate. {tokens: 40000}
- [ ] 3.2 After 3.1, write `deployment/FR-516/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_base_test.exs`; red while the unit gets no `GATEHOUSE_BASE`. Then pass `--setenv=GATEHOUSE_BASE=$restore` for `precommit` (design D3). Verify S1, S2 and `deployment/FR-471/S1`. Oracle: S2 fails when a prepush gets the variable too. {tokens: 15000}

## 4. Products (after the pin and a loop-host converge pass 3.2)

- [ ] 4.1 Axonn: run one offloaded precommit on the loop host for a branch that touches no assets, then delete the worktree setup text at `docs/agents/testing-runs.md:59-64` and `docs/agents/gates.md:128-129` in favour of `mix gatehouse.worktree.check`. Verify the offloaded precommit passes `assets.stale` and judges only the branch's files, and `mix gatehouse.worktree.check` exits 0 in a fresh `mix gatehouse.lane.new` worktree. {no-behavior: product adoption graded by FR-515, FR-516 and FR-1462} {tokens: 20000}
- [ ] 4.2 Reelsberry: in a fresh `mix gatehouse.lane.new` worktree, run `mix gatehouse.prepare` and `mix gatehouse.worktree.check`. Verify the first ran `cmd --app reelsberry_web mix assets.build`, and the second exits 0. {no-behavior: product adoption graded by FR-1461 and FR-1462} {tokens: 10000}

## 5. Measurement and gates

- [ ] 5.1 After 4.1, record in `docs/agents/measurements.md` the wall time of `lagrange-clone-prepare` on a warm Axonn seat, and of each of its four steps, from three runs. Verify the rows exist. {no-behavior: a measurement} {tokens: 10000}
- [ ] 5.2 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate prepare-every-loop-host-clone-the-same-way --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 15000}
