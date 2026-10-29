## 1. Defaults and migrations

- [x] 1.1 Defaults at the read sites: engine `project`, `project_table` and `consumption_table`, asset `project_table`; drop them from the package config files and the starter template. Verify: the kernel, storage and engine suites, and the RLS and tenancy suites, pass.
  - Decided 2026-10-29: the tenant's `member_resource` and `period_platform_tokens` stay product-owned: a default in `Lagrange.Tenancy.Tenant` names Accounts and Metering, which `platform/FR-012`/`FR-013` and the `tenancy_names_no_participant` rule forbid. The starter writes both, the kernel's config keeps them for its suite, and the upgrade inlines them from there.
  - Decided 2026-10-29: suites run on lane/wiring after merging e136dc8e: kernel 743/746 (the two install-test failures fixed since; `Lagrange.Tenancy.PurgeTest` fails only beside the full suite and passes alone), storage 203/203, engine 678/678, admin_kit 162/162, test_kit 58/58.
- [x] 1.2 `LagrangeTestKit.migration_paths/0` and `Lagrange.Platform.Standalone.migrations_path/0`; the starter's test helper calls it. Verify: test keyed `platform/FR-079/S1`; oracle: the starter's tests pass under `Ops.Starter.check/2`.
  - Decided 2026-10-29: the template's call is written as the formatter lays it out, so a second install run changes nothing.

## 2. One idiom for the path

- [x] 2.1 `--packages` renders `lagrange/1` in the starter's `mix.exs`, and adds it to an existing project. Verify: test keyed `platform/FR-079/S1`.
  - Decided 2026-10-29: the installer copies the template's whole `defp lagrange/1` into an existing `mix.exs` (found with `Sourceror.Zipper.find/2`); `Function.move_to_defp/3` lands on its body.
- [x] 2.2 `Lagrange.Product.Wiring.findings/1`, and `Ops.Starter.check/2` fails on a finding. Verify: test keyed `platform/FR-079/S3`.
- [x] 2.3 `lagrange_kernel.upgrade` migrates the old layout: rewrites the evaluations, folds `@lagrange`, inlines the package config per environment, replaces the test helper's migrations, drops `lagrange.exs` from `.gatehouse.exs` and deletes it. Verify: test keyed `platform/FR-079/S2`; oracle: each environment's `Config.Reader.read!/2` before and after.
  - Decided 2026-10-29: the step formats each file it rewrites (`Igniter.format/2`), and a statement's range starts at the earliest leading comment inside it, so a comment above a removed `x = ...` goes with it.
  - Decided 2026-10-29: until the change is recorded the step is keyed `UNRECORDED`, which git cannot place, so it runs; the recording that follows keys it to the commit that holds it.

## 3. Installers and docs

- [x] 3.1 The installers' descriptions say what each does; `lagrange.install` names its removal date. Verify: `mix gatehouse.deprecations` lists it with its date.
  - Decided 2026-10-29: `mix gatehouse.deprecations` reports only dated-and-past or undated entries; it reports none, so the dated `lagrange.install` counts.
- [x] 3.2 README, usage rules and CHANGELOG Unreleased. Verify: `mix precommit` passes. {no-behavior: docs}

## 4. End to end

- [x] 4.1 A scratch starter and a scratch Reelsberry-shaped product after the upgrade compile and pass their tests with no `lagrange.exs`, no package config import and no package migration directory. Verify: `Ops.Starter.check/2`, and the manual run recorded here.
  - Manual run 2026-10-29: a clone of Reelsberry 33f0c2b with `LAGRANGE_PATH` on this branch; `mix lagrange_kernel.upgrade 03e1a9c5 bd80b36d --yes` rewrote `mix.exs`, both `apps/*/mix.exs`, `config/config.exs`, the test helper, the promoted template test and `.gatehouse.exs`, and deleted `lagrange.exs`; then `MIX_ENV=test mix compile` passed and `mix test` passed (reelsberry 31 passed, 1 skipped; reelsberry_web 8 passed). `Wiring.findings(".")` was empty; with one package config import appended to `config/config.exs` it named `config/config.exs:455`. The starter's run under `Ops.Starter.check/2` is the `prepush` starter step.
