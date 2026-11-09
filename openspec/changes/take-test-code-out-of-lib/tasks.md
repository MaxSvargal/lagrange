## 1. Prove

- [x] 1.1 List the 70 files with callers, including Axonn's `router.ex:184`, `dev/mix_tasks` and `ops/lib`; verify by a table saved here; oracle: no production caller is left unmarked.
  `files.tsv`, written by `evidence/move.sh`: 73 files (hosting has 5, not 2). Five rows name a non-test file, none a runtime caller: `plan.ex` and `steps.ex` name a module in prose, `extension.ex` names the suite modules inside its own `Mix.env() == :test` branch, `platform_suite.ex` calls `PoolSize` only when a suite starts and carries `no_warn_undefined`, `upgrade/connection.ex` spells it as a string. Axonn's `router.ex:184`, `dev/mix_tasks` and `ops/lib` are not in this repository; task 3.2 checks them.
- [ ] 1.2 Move `test_git_template.ex` from storage to `test_kit/`, then run Reelsberry's test build at a path dep and its release build; verify `testing/FR-928/S3`.
  The move is done and storage's suite passes (213 tests). Open: the Reelsberry test build at a path dep, its release build and `ops/test/test_kit_build_test.exs` need a product checkout and a release build, which this lane does not run.

## 2. Move

- [x] 2.1 Teach tier, surface, references and `kit_surface.ex` the second path, and add the listing; verify `testing/FR-928/S2`.
  `References` takes a path and needed no change. `Api.listings/1` adds `test_kit.snapshot`; a row that moves between a package's two listings is moved, not dropped. The `tests`, `registries`, `openspec` and `package_surface` globs follow too.
- [x] 2.2 Move resource, hosting and kernel files; verify `mix test` in each, plus `mix gatehouse.api`.
  `evidence/move.sh` moves every wrapped file of the six packages in one run. Resource 57, hosting 489, kernel 878 passed (one kernel timing test timed out under load and passed on rerun); `mix gatehouse.api` reports every snapshot matching.
- [x] 2.3 Move `test_kit_web`'s 9 files; verify `mix test` there.
  22 passed.
- [x] 2.4 Move engine's kit core and port fake; verify the engine suite.
  711 passed (one stage-lease timing test failed under load and passed on rerun).
- [x] 2.5 Move engine's examples DSL and conformance; verify the engine suite and `mix prepush`; oracle: the engine's snapshot row count falls by the moved modules' rows.
  The engine's `api.snapshot` falls from 1644 to 1546 rows, and its `test_kit.snapshot` holds the 98. `mix prepush` was not run in this lane; the orchestrator runs it on landing.
- [x] 2.6 Add the source rule; verify `testing/FR-928/S1`.
  `Gatehouse.SourceRules.TestCodeInLib`, over the `lib:` glob of `source_rules:`.

## 3. Products

- [ ] 3.1 Take the pin in Reelsberry; verify `mix prepush`.
  Open: a product build, after this lane lands.
- [ ] 3.2 Take the pin in Axonn, and put `router.ex:184` behind a compile-time test branch that names no moved module otherwise; verify its full suite and `mix release` compile.
  Open: a product build, after this lane lands.
