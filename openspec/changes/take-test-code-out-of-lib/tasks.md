## 1. Prove

- [ ] 1.1 List the 70 files with callers, including Axonn's `router.ex:184`, `dev/mix_tasks` and `ops/lib`; verify by a table saved here; oracle: no production caller is left unmarked.
- [ ] 1.2 Move `test_git_template.ex` from storage to `test_kit/`, then run Reelsberry's test build at a path dep and its release build; verify `testing/FR-928/S3`.

## 2. Move

- [ ] 2.1 Teach tier, surface, references and `kit_surface.ex` the second path, and add the listing; verify `testing/FR-928/S2`.
- [ ] 2.2 Move resource, hosting and kernel files; verify `mix test` in each, plus `mix gatehouse.api`.
- [ ] 2.3 Move `test_kit_web`'s 9 files; verify `mix test` there.
- [ ] 2.4 Move engine's kit core and port fake; verify the engine suite.
- [ ] 2.5 Move engine's examples DSL and conformance; verify the engine suite and `mix prepush`; oracle: the engine's snapshot row count falls by the moved modules' rows.
- [ ] 2.6 Add the source rule; verify `testing/FR-928/S1`.

## 3. Products

- [ ] 3.1 Take the pin in Reelsberry; verify `mix prepush`.
- [ ] 3.2 Take the pin in Axonn, and put `router.ex:184` behind a compile-time test branch that names no moved module otherwise; verify its full suite and `mix release` compile.
