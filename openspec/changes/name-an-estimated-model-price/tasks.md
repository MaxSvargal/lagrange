## 1. Prices

- [x] 1.1 Split unset from malformed in `Config` and add the `unpriced_price` boot check (D1); verify `model-access/FR-071/S1` and `S2` in `packages/lagrange_model_access/test/lagrange/model_access/unpriced_price_check_test.exs`; oracle: a check that answers `:warn` whenever `unpriced_usd_per_mtok/0` is `nil` fails S2.
- [x] 1.2 Add `Catalog.told_estimate/1` and call it from `Api` (D2); verify `model-access/FR-072/S1` in `packages/lagrange_model_access/test/lagrange/model_access/estimated_price_test.exs`; oracle: logging on every call fails S1's one-warning assertion.

## 2. Tests that guard less than they claim

- [x] 2.1 Drive `model-access/FR-070/S3` through `Roles.Model` (D3); verify the scenario passes; oracle: a model role that skips `Budget.settle/4` for an estimated turn fails it, where the current by-hand test passes.
- [x] 2.2 Reproduce the `platform/FR-073/S2` flake (D4) with `--repeat-until-failure 200`, record the seed and output here, fix the cause; verify 200 repeats pass; oracle: the recorded seed fails before the fix.
  - D4's command alone (`lagrange_doctor_test.exs:43 --repeat-until-failure 200`) passes all 200 runs on the unfixed tree: the flake needs a concurrent async module.
  - Cause: `Lagrange.Promoted.InjectCredentialsNotOsEnv.TestEnvTest` (`async: true`, `test/promoted/inject_credentials_not_os_env/test_env_test.exs`) set the node's `Mix.env(:prod)` around a `Code.compile_string/1`. Meanwhile the doctor's `named_modules` read `Mix.Project.build_path()` as `_build/prod`, found no framework beams, and failed every framework name the package names. Not shared config, so the test kit's config isolation is unchanged.
  - Reproduced, unfixed: `mix test test/mix/tasks/lagrange_doctor_test.exs:43 test/promoted/inject_credentials_not_os_env/test_env_test.exs --repeat-until-failure 200` failed on its first run, seed 600751: `assert Enum.all?(printed, &String.starts_with?(&1, "ok "))` false, the printed lines `fail named_modules config/config.exs:12 names Lagrange.Engine, which no compiled framework code knows`, and so on per name. The whole doctor file with that module failed on run 2, seed 438774: S1 counted 457 failing lines for 2. The async suite failed on run 3, seed 726940, with four doctor tests. A seed alone does not replay it: the race is on timing, and seed 438774 passed three reruns.
  - Fix: the test compiles the `:prod` reader from source with `Mix.env()` replaced by `:prod`, so no test writes the node's Mix env.
  - Verified after the fix: the reproducing command, both whole files, `--repeat-until-failure 200`: 201 of 201 runs `Result: 11 passed`.

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate name-an-estimated-model-price --strict`.
