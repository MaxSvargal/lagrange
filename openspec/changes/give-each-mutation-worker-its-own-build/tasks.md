## 1. Worker builds

- [ ] 1.1 Write `verification/FR-9118/S1` and `S2` first in `packages/gatehouse/test/gatehouse/mutation/worker_build_test.exs` over the fixture project; red while every child sees the app's build. Then seed one hard-linked `MIX_BUILD_PATH` per worker in `Gatehouse.Mutation.Runner` when `jobs > 1`, and remove the folders when the run ends. Verify S1, S2 and `mutation_test.exs`. {tier: standard}

## 2. Honest scores

- [ ] 2.1 Write `verification/FR-9119/S1` and `S2` first in `packages/gatehouse/test/gatehouse/mutation/infra_test.exs`; red while both mutants read `killed`. Then add the `infra` and `flaky` outcomes to `Gatehouse.Mutation.Mutant`, the alone re-run and the kill confirmation to `Gatehouse.Mutation.Runner`, and the two counts to `Gatehouse.Mutation.Report`. Verify S1, S2 and `mutation_test.exs`. {tier: standard}

## 3. Tag selection

- [ ] 3.1 Write `verification/FR-9120/S1` and `S2` first in `packages/gatehouse/test/gatehouse/mutation/tags_test.exs`; red while `--tests-tag` is an unknown flag. Then add `--tests-tag` and `--exclude-tag` to `Gatehouse.Mutation.CLI` and pass them to every child in `Gatehouse.Mutation.Runner.mix_test/6`. Verify S1, S2. {tier: standard}

## 4. Measure

- [ ] 4.1 {no-behavior: measurement} Run the 20 `lagrange_model_access` mutants of kit-verify3-1201 twice with `--jobs 6` and once with `--jobs 1`; record as `MEASURED <date>` in `docs/agents/measurements.md` that the two parallel runs agree with each other and with the serial run on killed and survived, and the `infra` and `flaky` counts. {tier: standard}
