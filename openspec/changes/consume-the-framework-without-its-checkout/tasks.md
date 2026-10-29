## 1. Defaults and migrations

- [ ] 1.1 Defaults at the read sites: tenant `member_resource` and `period_platform_tokens`, engine `project`, `project_table` and `consumption_table`, asset `project_table`; drop them from the package config files and the starter template. Verify: the kernel, storage and engine suites, and the RLS and tenancy suites, pass.
- [ ] 1.2 `LagrangeTestKit.migration_paths/0` and `Lagrange.Platform.Standalone.migrations_path/0`; the starter's test helper calls it. Verify: test keyed `platform/FR-079/S1`; oracle: the starter's tests pass under `Ops.Starter.check/2`.

## 2. One idiom for the path

- [ ] 2.1 `--packages` renders `lagrange/1` in the starter's `mix.exs`, and adds it to an existing project. Verify: test keyed `platform/FR-079/S1`.
- [ ] 2.2 `Lagrange.Product.Wiring.findings/1`, and `Ops.Starter.check/2` fails on a finding. Verify: test keyed `platform/FR-079/S3`.
- [ ] 2.3 `lagrange_kernel.upgrade` migrates the old layout: rewrites the evaluations, folds `@lagrange`, inlines the package config per environment, replaces the test helper's migrations, drops `lagrange.exs` from `.gatehouse.exs` and deletes it. Verify: test keyed `platform/FR-079/S2`; oracle: each environment's `Config.Reader.read!/2` before and after.

## 3. Installers and docs

- [ ] 3.1 The installers' descriptions say what each does; `lagrange.install` names its removal date. Verify: `mix gatehouse.deprecations` lists it with its date.
- [ ] 3.2 README, usage rules and CHANGELOG Unreleased. Verify: `mix precommit` passes. {no-behavior: docs}

## 4. End to end

- [ ] 4.1 A scratch starter and a scratch Reelsberry-shaped product after the upgrade compile and pass their tests with no `lagrange.exs`, no package config import and no package migration directory. Verify: `Ops.Starter.check/2`, and the manual run recorded here.
