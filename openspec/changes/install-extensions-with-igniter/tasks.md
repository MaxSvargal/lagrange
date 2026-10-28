## 1. Installers

- [ ] 1.1 `<package>.install` for billing, storage, model access, the admin kit and hosting. Verify: tests keyed `platform/FR-074/S1`, `S2` with `Igniter.Test`; oracle: the diff of the fixture product, and an empty diff on a second run.
- [ ] 1.2 Rename `lagrange.install` to `lagrange_gen.install` with the old name as an alias. Verify: `mix igniter.install lagrange_gen` runs it in a fixture project.
- [ ] 1.3 `lagrange_kernel.install` codemods `mix.exs` and config in an existing project. Verify: a fixture project's own dependency survives the install; oracle: its `deps/0`.
- [ ] 1.4 `mix lagrange.gen.extension` writes an `install` task with the package. Verify: the generated package's installer test passes.
- [ ] 1.5 Usage rules and CHANGELOG Unreleased per package. Verify: `mix precommit` passes. {no-behavior: docs}
