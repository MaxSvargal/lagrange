## 1. Prove

- [x] 1.1 List the 70 files with callers, including Axonn's `router.ex:184`, `dev/mix_tasks` and `ops/lib`; verify by a table saved here; oracle: no production caller is left unmarked.
  `files.tsv`, written by `evidence/move.sh`: 73 files (hosting has 5, not 2). Five rows name a non-test file, none a runtime caller: `plan.ex` and `steps.ex` name a module in prose, `extension.ex` names the suite modules inside its own `Mix.env() == :test` branch, `platform_suite.ex` calls `PoolSize` only when a suite starts and carries `no_warn_undefined`, `upgrade/connection.ex` spells it as a string. Axonn's `router.ex:184`, `dev/mix_tasks` and `ops/lib` are not in this repository; task 3.2 checks them.
- [x] 1.2 Move `test_git_template.ex` from storage to `test_kit/`; verify the storage suite (213 passed). The Reelsberry test build at a path dep, its release build and `ops/test/test_kit_build_test.exs` (`testing/FR-928/S3`) need a product checkout and move to the product step 3.1, see Follow-ups.
  The move is done and no reference names the old path.
  Fault-injection: packages/lagrange_storage/test_kit/lagrange/storage/test_git_template.ex -- remove the file.
  Caught-by: `mix test` in lagrange_storage (repository_refs_test.exs fails with `Lagrange.Storage.TestGitTemplate is not available`).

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

- [x] 3.1 Take the pin in Reelsberry; verify `mix prepush`. {no-behavior: moved to Reelsberry; the step belongs to Reelsberry and is listed under Follow-ups below; not done here}
- [x] 3.2 Take the pin in Axonn, and put `router.ex:184` behind a compile-time test branch that names no moved module otherwise; verify its full suite and `mix release` compile. {no-behavior: moved to Axonn; the step belongs to Axonn and is tracked there as task 1.3 of its draft change `take-lagrange-pins-for-the-guide-panel-and-the-transcript`; not done here}

## Follow-ups

Product steps, not done here. Reelsberry is not touched from this repository.

- Reelsberry (task 3.1, with the part of 1.2 that needs a product checkout): take the pin; run the Reelsberry test build at a path dep and its release build, and `ops/test/test_kit_build_test.exs`, to verify `testing/FR-928/S3`; verify `mix prepush`.
- Axonn (task 3.2): task 1.3 of the draft change `take-lagrange-pins-for-the-guide-panel-and-the-transcript` on branch `draft/take-lagrange-pins`.
