## 1. One writer per lock (ship now)

- [x] 1.1 Add the lock-to-writer table to `Gatehouse.DepsAudit`, read every tracked `mix.lock` with a `mix.exs` beside it, and name the lock and its writer in each finding; verify `testing/FR-941/S1`, `S2` and `testing/FR-938/S1`'s fix line; oracle: a fixture advisory in `docker/sandbox-prewarm/mix.lock` that the audit on `main` passes.
- [ ] 1.2 Add `--update <package>` to `mix lagrange_gen.prewarm.lock`; verify `testing/FR-938/S1` end to end with Docker; oracle: after the printed line, `prewarm_lock` passes and the lock keeps `[:mix]` on every hex entry.
  Open: `--update` is built and tested against a stub runtime; the end-to-end run needs Docker, which this window forbids.

## 2. Updates that keep the prebuilt lock in step

- [x] 2.1 Run the prebuilt writer after `Gatehouse.Maintain`'s `deps.update`; verify `testing/FR-938/S2`; oracle: the maintenance commit's tree passes `prewarm_lock`.
- [x] 2.2 Carry shared versions in `mix lagrange.upgrade`, then rewrite the prebuilt lock; verify `platform/FR-108/S1`–`S3`; oracle: a fixture product at ecto 3.14.2 upgraded to a fixture ref at 3.14.3.
  Note: the fixture moves `nimble_options` 1.1.1 to 1.2.0, the pair in the offline hex cache, with a fake prebuilt writer; the real writer needs Docker.

- [x] 2.3 Add `generated:` to `.gatehouse.exs` and the `generated` step, and move `prewarm_lock` and the codemap check into its rows; verify `testing/FR-1007/S1` to `S3` over a fixture project with a fake writer; oracle: on `main` a fixture project's hand-edited generated file with no per-file check passes `mix precommit`.
  Verify: `packages/gatehouse/test/gatehouse/generated_test.exs` (S1 to S3, a fake `mix` on PATH as the writer), written and not run in this lane.
  Note: Lagrange commits neither file: its codemap tables go to `_build/docs/` and it holds no `docker/sandbox-prewarm`. The `generated:` key and the `:generated` and `:"generated.heavy"` steps are Gatehouse's; Axonn registers its prebuilt lock (heavy) and the steps with the pin that carries this, alongside 7.1.
  Fault-injection: with no `generated` step, S1's hand-edited lock passes.
  Caught-by: `testing/FR-1007/S1`.

## 3. Static steps stay independent

- [x] 3.1 Add the edge check to `mix gates.check`; verify `testing/FR-939/S2`, then `testing/FR-939/S1` over Lagrange's own prepush list with two injected static failures; oracle: the check fails on a list with one added `needs:` edge.

## 4. The hook reads the record

- [x] 4.1 Record `prepush<TAB>commit<TAB>tree` on a full clean pass, and add `mix gatehouse.passed`; verify `testing/FR-940/S3`; oracle: a dirty tracked file leaves no row.
- [x] 4.2 Switch `.githooks/pre-push` to `mix gatehouse.passed prepush <sha>` and drop the keepalive note from `docs/agents/gates.md`; verify `testing/FR-940/S1` and `S2` in a scratch repository; oracle: the hook on an unrecorded head exits 1 naming `mix prepush` and spawns no `mix test`.

## 6. Package-test verdicts and surface products (ship now)

- [x] 6.1 Reproduce on the current code: a fixture package with three tests holding one key passes the `package_tests` step and fails `clean!(:overlap)`; then move the checks of `Ops.PackageTests` and `Gatehouse.Tests.SuiteChecks` into one verdict table, run all of it from `Runs.package_tests/1`, and make an unbaselined duplicate key blocking; verify `testing/FR-1021/S1` to `S4`; oracle: S1 passes the step on the current code.
  Verify: `ops/test/gates/package_tests_verdict_test.exs` (S1, S2, S4), written and not run in this lane; the orchestrator runs it.
  Fault-injection: the step on `SuiteChecks.report/2` alone passes S1 (an unbaselined duplicate is `report: true`) and names no vocabulary finding in S2.
  Caught-by: `testing/FR-1021/S1`, `S2`.
- [x] 6.2 Make `clean!/1` in `package_tests_test.exs` read the table's blocking checks, and fail a check the suite asserts that the table lacks; verify `testing/FR-1021/S3` and the promoted suite.
  Verify: `testing/FR-1021/S3` in `package_tests_test.exs`, written and not run in this lane.
  Fault-injection: `clean!(:unlisted_check)` on the old `clean!/1` asserts findings of an unknown check instead of failing on the table.
  Caught-by: `testing/FR-1021/S3`.
- [x] 6.3 Replace `package_surface: [products:]`'s `tmp/canary` globs with a commit per product of `ops/canary.exs`, fetched into `tmp/surface/<product>@<sha>`, print the commits in the verdict, and add the bump command; verify `testing/FR-1022/S1` to `S4`; oracle: on the current code S1 gives two verdicts after a canary run that moves `tmp/canary/axonn`.
  Verify: `packages/gatehouse/test/gatehouse/package_surface/recorded_products_test.exs` (S1 to S4), written and not run in this lane. The rows record Axonn `ea417e56` and Reelsberry `96387c49` (their `main` heads on 2026-12-03); `dead LagrangeTestKit.Clock.freeze/1` left `surface.baseline` because Axonn at that commit calls it.
  Fault-injection: with `products:` as the `tmp/canary` globs, S1 gives two verdicts and S2 only reports the moved row.
  Caught-by: `testing/FR-1022/S1`, `S2`.

## 7. Consumers

- [ ] 7.1 Hand Axonn the removal of `sandbox.prewarm_audit` and its gate row as a change in Axonn's tree; verify Axonn's `mix prepush` after its pin bump reports the prewarm lock's advisories through `deps.audit` alone.
  Open: Axonn's tree is outside this Lagrange worktree, and its `mix prepush` follows a pin bump the orchestrator lands.
