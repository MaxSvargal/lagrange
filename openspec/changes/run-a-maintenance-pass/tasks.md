## 1. Maintain

- [ ] 1.1 `mix lagrange.maintain`. Verify: tests keyed `testing/FR-302/S1`, `S2` on a temporary repo; oracle: the branch's commit list and the unchanged refs.
- [ ] 1.2 `--json`, the existing-branch refusal and the dirty-tree refusal. Verify: tests keyed `testing/FR-302/S3`, `S4`; oracle: the parsed JSON and the unchanged refs.
- [ ] 1.3 Report mode for `package_surface` and `registries`, and one gated deletion commit per dead function. Verify: test keyed `testing/FR-302/S5` on a temporary repo; oracle: the commit list and the summary.
- [ ] 1.4 Usage rules name the task and say the product picks the schedule. Verify: `mix precommit` passes. {no-behavior: docs}

## 2. Maintenance items

- [x] 2.1 Export purge finds a top-level resource's rows by its primary key, not an `id` field. Verify: the purge test over a resource keyed by another attribute; oracle: the rows left.
  - Decided 2026-10-29: `Purge.purge/2` pages by the primary key and deletes children through the parent relationship's destination attribute; the keyset filter moved from `Export` to `Purge.after_row/2`, shared by both.
- [x] 2.2 A product `assert_isolated` test runs `async: false`. Verify: the test kit's test of the refusal or its usage-rules line; oracle: the raised message.
  - Decided 2026-10-29: enforced in `LagrangeTestKit.RowLevelSecurity`, which `assert_isolated/2` runs through: an `async: true` caller raises before any table is altered; the usage rules say so.
- [x] 2.3 `mix lagrange.doctor --env` has a test. Verify: the doctor test of the `--env` path; oracle: the printed lines.
  - Decided 2026-10-29: the rerun is tested by setting the node's Mix env to `:dev` and naming `test`, so the child reuses the compiled test build.
- [x] 2.4 Complexity and options ceilings hold without raising: gatehouse moduledocs, model_access modules over 400, web_kit moduledocs, engine and resource options. Verify: `mix gatehouse.complexity` and `mix gatehouse.surface` pass. {no-behavior: refactor}
  - Decided 2026-10-29: gatehouse moduledocs back at its ceiling (`DocRules` trimmed); model_access modules and web_kit moduledocs were already within theirs; the format pass pushed `Images.make/3` and `Engine.Message` over, both trimmed back. The engine (102 > 96) and resource (29 > 27) options rows stay deferred: every option has a consumer across the packages and products, so removing one breaks a product's DSL; the kernel's row is the inversion change's. The other rows over their ceilings are over on main too.
- [x] 2.5 The model_access boot check is silent for a product module whose app lacks the extension dependency. Verify: the boot-check test with `FixtureProduct`; oracle: the captured log.
  - Decided 2026-10-29: the root is `Lagrange.Config.ash_domains/0`, which read only the product app's dependency closure; it now also reads every loaded app built on the product app, so a package's test with a fixture product held by a dependency sees its own domains (the boot check and `Tenancy.Content` both). A release is unchanged: nothing is built on its product app. Also gave the purge test's `KeyedNote` a kept `tenant_content` (the content-declared test).
- [x] 2.6 Precommit's format step covers `packages/**`, and gatehouse's files are formatted. Verify: `mix format --check-formatted` across the packages passes. {no-behavior: tooling}
  - Decided 2026-10-29: the root `.formatter.exs` names `packages/*` as subdirectories, so each package keeps its own formatter, and the diff planner hands the step a package's `mix.exs`, `.formatter.exs` and `{config,dev,lib,test}` sources. 338 files formatted; 29 owned by other lanes in flight (`packages/lagrange_host/**`, `packages/lagrange_hosting/test/**`, kernel `platform_application.ex`) are left to those lanes, whose diffs the step now checks.
- [x] 2.7 `/agents/live` renders with zero pipelines. Verify: the admin kit LiveView test; oracle: the rendered empty state.
  - Decided 2026-10-29: the page reads and renders with no pipeline registered (`#live-queues`, no `#live-error`); the kit test starts `AtlasLive.Feed` itself, as the product supervises it.
- [x] 2.8 Tracing egress `with_old_names` is tested or removed. Verify: the tracing test or `git grep with_old_names` empty.
  - Decided 2026-10-29: already tested: `observability/FR-011/S2` asserts the exported span carries `axonn.run_id` beside `lagrange.run_id`; the old names stay while products pin the rename.
- [x] 2.9 Billing mounts `/webhooks/stripe` through the extension routes. Verify: the billing routes test; oracle: the route list and a non-404 response.
  - Decided 2026-10-29: the platform's billing notification path is `/billing/webhooks/:source` (`/webhooks/stripe` is a generated app's payments path). `Lagrange.Billing.Extension.routes/0` mounts it on `LagrangeWeb.BillingNotificationController`, the controller moved into the web kit from axonn_web; axonn drops its own scope when it adopts `lagrange_routes/1` with billing registered.
- [x] 2.10 The split's 3.2 schema diff has a committed test. Verify: the test.
  - Decided 2026-10-29: the split's pre-split dump cannot be a committed oracle (it existed only before the split and would break on every later migration), so the committed test takes the property it guarded: a database migrated from empty through every package layer holds each registered resource's table and columns (`packages/lagrange_model_access/test/lagrange/platform/first_run_schema_test.exs`; checked against a flipped oracle).
- [ ] 2.11 Internal-only modules carry `@doc false`; product-called functions carry a `@doc` and a usage-rules line. Verify: `mix gatehouse.surface` passes. {no-behavior: docs}
- [x] 2.12 lagrange_app KitStandaloneTest passes with the test kit's examples. Verify: the test.
  - Decided 2026-10-29: the two serial kit tests (`renamed_variables`, `tenant_isolation_row_level_security`) are not usage examples; they moved to `test/lagrange_test_kit/`, so every example stays `async: true`.
- [x] 2.13 lagrange_gen InstallTest's path regex matches long tree paths. Verify: the test from a long path.
  - Decided 2026-10-29: already fixed on main by the generator rename (`path:\s+"` tolerates the wrapped `path:` line); the test passes here (7).
- [ ] 2.14 Load flakes fixed at the root (sync on messages, not timeouts): LagrangeAsTest S1, EnqueueFailure, InjectedCredentialFunding, HaltedTurnTest, LeftRunning, NextTest, AgentRunStranded. Verify: each test under `--repeat-until-failure` with the package suite in parallel.
- [x] 2.15 Molecule scenarios and HostWideNamesTest use a per-run container name and clean up only their own. Verify: two runs side by side.
  - Decided 2026-10-29: moved to the lagrange_host generic-deploy change.
- [ ] 2.16 `services.env` pins the current mise. Verify: `mix precommit` passes. {no-behavior: config}
- [ ] 2.17 `mix openspec.evidence` exists or no doc names it. Verify: `mix openspec.check`'s doc references.
- [x] 2.18 lagrange_host `playbook.ex` reads its playbook without `Code.eval_file`. Verify: `mix gatehouse.surface` passes and the playbook test.
  - Decided 2026-10-29: moved to the lagrange_host generic-deploy change.
- [ ] 2.19 lagrange_hosting reads its OS env in config/runtime only. Verify: `mix gatehouse.surface` passes.
- [x] 2.20 The objects sync and the deploy alert silence cover every product in the inventory. Verify: the molecule `products` scenario.
  - Decided 2026-10-29: moved to the lagrange_host generic-deploy change.
- [x] 2.21 The gateway AppArmor unit in the molecule image. Verify: the molecule scenario, or an Operator bullet.
  - Decided 2026-10-29: moved to the lagrange_host generic-deploy change.
- [x] 2.22 ExportRun and ExportDownload reads hold under enforced RLS. Verify: a test under a non-BYPASSRLS role, or an Operator bullet.
  - Decided 2026-10-29: already covered: `platform/FR-078/S5/export-writes-per-tenant` reads and writes both under `LagrangeTestKit.RowLevelSecurity.enforced/3`, whose role is checked to be neither superuser nor BYPASSRLS; it passes.
- [ ] 2.23 lagrange_hosting proof_redirect "redirect loop" test is stable under load (econnrefused once). Verify: the test under `--repeat-until-failure` beside the package suite.
