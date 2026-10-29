## 1. Installers

- [x] 1.1 `<package>.install` for billing, storage, model access, the admin kit and hosting. Verify: tests keyed `platform/FR-074/S1`, `S2` with `Igniter.Test`; oracle: the diff of the fixture product, and an empty diff on a second run.
  - Decided 2026-10-29: a shared `Lagrange.Product.Installer` in `lagrange_kernel` does the work; each package's task calls it, since every extension depends on the kernel.
  - Decided 2026-10-29: a product without an `extensions` section gets the loaded default set written out plus the new extension, so what it runs changes only by that extension.
  - Decided 2026-10-29: config keys go to `config/runtime.exs` only when the option has a default and no config file sets it; a key without a default is left to the doctor's `is unset` fix.
  - Decided 2026-10-29: `lagrange_routes()` is added only to a router that already has `shell_pipelines`; otherwise a warning. No current extension has routes.
  - Decided 2026-10-29: the admin kit is not a `Lagrange.Extension`; its installer creates the admin router, product admin and endpoint when absent and their config keys, and notes that the endpoint goes in the supervision tree.
  - Decided 2026-10-29: hosting's installer adds a notice to name the product port in `options:`; the port module is the product's to write.
  - Decided 2026-10-29: the S1/S2 tests live in `lagrange_model_access`, which depends on storage, billing and the kernel and already runs the doctor.
- [x] 1.2 Rename `lagrange.install` to `lagrange_gen.install` with the old name as an alias. Verify: `mix igniter.install lagrange_gen` runs it in a fixture project.
  - Decided 2026-10-29: `Mix.Tasks.Lagrange.Install` stays as a deprecated alias that composes `lagrange_gen.install` with a notice.
- [x] 1.3 `lagrange_kernel.install` codemods `mix.exs` and config in an existing project. Verify: a fixture project's own dependency survives the install; oracle: its `deps/0`.
  - Decided 2026-10-29: the task is `Mix.Tasks.LagrangeKernel.Install`; `lagrange_platform.install` composes it, so `mix igniter.new --install lagrange_platform` keeps working.
  - Decided 2026-10-29: `mix.exs` gains only missing deps (the template's entries, appended), `mod` and `elixirc_paths` when absent; an existing config file gains each key path no top-level `config` call sets, plus missing non-config nodes (`if` blocks, `import_config`); a missing config file is written from the template.
  - Decided 2026-10-29: `README.md` and `test/test_helper.exs` are replaced only while they are `mix new`'s stock files; every other starter file is written only when absent.
- [x] 1.4 `mix lagrange.gen.extension` writes an `install` task with the package. Verify: the generated package's installer test passes.
  - Decided 2026-10-29: the scaffold depends on `lagrange_kernel` (for the installer) and optional `igniter`, and writes `test/test_helper.exs`; the kernel test compiles the generated task and runs the generated test's function directly instead of a nested `mix test`.
- [x] 1.5 Usage rules and CHANGELOG Unreleased per package. Verify: `mix precommit` passes. {no-behavior: docs}
