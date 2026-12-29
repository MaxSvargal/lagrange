## 1. Callbacks

- [x] 1.1 Add the optional `internal_routes/0`, `endpoint_plugs/0`, `setup_steps/0`, `operator_commands/0`, `rehearsal_rewrites/0` and `renamed_workers/0` to `Lagrange.Extension`, with empty defaults in `@empty`. Verify by compiling every package unchanged. Oracle: a missing default makes `mix compile --warnings-as-errors` fail in billing. Done: resource and billing compile clean.
  Fault-injection: packages/lagrange_resource/lib/lagrange/extension.ex -- `renamed_workers` loses its empty default
  Caught-by: packages/lagrange_kernel/test/lagrange/renamed_workers_test.exs -- "boot points an available job at the current module and the queue completes it"

## 2. Web

- [x] 2.1 Add `LagrangeWeb.Extension` (children, the API routes moved from Axonn's `axonn_web/api/*`) and `LagrangeAdminWeb.Extension` (`AtlasLive.Feed`). Verify `web-shell/FR-431/S1`. Oracle: without registration, the feed is not running. Done: web kit and admin kit extension tests pass; the admin feed test is in the admin kit.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/extension.ex -- the identity announcement left out of `children/1`
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/extension_test.exs -- "the kit's processes run in a product that starts none of them"
- [x] 2.2 Move hosting's web face into `Lagrange.Hosting.Web.*` as plugs (design D1), add `plug` to hosting's deps, and declare `routes/0`. Verify `web-shell/FR-431/S2`. Oracle: with `/gateway/v1` unmounted, S2 answers 404. Done: hosting routes_test passes (forged tokens reach the gateway and the API).
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/extension.ex -- `/gateway/v1` unmounted
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/web/routes_test.exs -- "the AI gateway answers under /gateway/v1"
- [x] 2.3 Add `lagrange_internal_routes/1` and hosting's `internal_routes/0`. Verify `web-shell/FR-432/S1`. Oracle: expanding the routes in the public router makes the public request answer. Done: internal_routes_test passes; the public endpoint answers 404.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/extension.ex -- `/internal/release` left out of `internal_routes/0`
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/web/internal_routes_test.exs -- "the release answers on the internal router"
- [x] 2.4 Add `lagrange_endpoint_plugs/0` and hosting's ColdStart. Verify `web-shell/FR-433/S1` with the cold-start cases from Axonn's plug test. Oracle: without the call, the stopped host's request reaches the router. Done: cold_start_test passes (503, one job, unread body, no restart, own hosts pass).
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/extension.ex -- `endpoint_plugs/0` returns no ColdStart
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/web/cold_start_test.exs -- "a stopped host is told to wait, and one start is enqueued"

## 3. Setup and commands

- [x] 3.1 Add `Lagrange.Platform.Release.setup/0` (design D4) with `harden` in the kernel, and declare the model-access and billing seeds. Point `lagrange_release_module` and `lagrange_backup_rehearsal_module` at it. Verify `platform/FR-224/S1` and `S2`, and a `product-setup` template test for `my_shop`. Oracle: the old `capitalize` default renders `My_shop.Release`. Done: platform_release_setup_test and the host release_module_default_test pass.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/defaults/main.yml -- the release module derived with `capitalize`
  Caught-by: packages/lagrange_host/test/release_module_default_test.exs -- "a product named my_shop gets a setup unit that runs the framework's setup"
- [x] 3.2 Add `operator_commands/0` declarations, `mix lagrange.op` and `Release.op/2`. Verify `platform/FR-225/S1` and `S2`. Oracle: an unknown name exits 0. Done: operator_commands_test passes; hosting declares db.provisioner.
  Fault-injection: packages/lagrange_kernel/lib/mix/tasks/lagrange.op.ex -- an unknown command name printed as a success
  Caught-by: packages/lagrange_kernel/test/lagrange/operator_commands_test.exs -- "an unknown name exits non-zero listing the declared commands"

## 4. Boot and config

- [x] 4.1 Add the kernel's `:mailer` boot check. Verify `platform/FR-226/S1`. Oracle: the check returns `:ok` with the key unset. Done: `mailer_boot_check_test.exs` passes.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_kernel.ex -- the mailer check passes with the UnisenderGo key unset
  Caught-by: packages/lagrange_kernel/test/lagrange/mailer_boot_check_test.exs -- "a production boot with UnisenderGo and no key stops naming the key"
- [x] 4.2 Ship `priv/config/dotenv.exs` and add the `import_config` line to `lagrange_kernel.install`. Verify `platform/FR-227/S1` in a fixture worktree. Oracle: without the gitdir fallback, the worktree prints `false`. Done: `dotenv_test.exs` passes; Wiring admits a `priv/` import found through `deps_paths`.
  Fault-injection: packages/lagrange_kernel/priv/config/dotenv_load.exs -- no gitdir fallback to the main checkout's file
  Caught-by: packages/lagrange_kernel/test/lagrange/dotenv_test.exs -- "a worktree without its own variables file reads the main checkout's"
- [x] 4.3 Add the `LAGRANGE_HTTP_BIND`, sandbox password, maintenance database and `SANDBOX_CREDENTIAL_KEY` rows, then each row of Axonn's `environment.ex` that names a framework variable to its owning extension. Add `config_keys_cover_reads_test.exs`. Verify `platform/FR-228/S1` and `S2`. Oracle (SCR-001): deleting hosting's `LAGRANGE_SANDBOX_TOOLCHAIN` row fails S2, naming `sandbox_settings.ex:77`. Done: `http_bind_test.exs` and `config_keys_cover_reads_test.exs` pass.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/extension.ex -- renamed the `LAGRANGE_SANDBOX_TOOLCHAIN` row's variable
  Caught-by: packages/lagrange_kernel/test/lagrange/config_keys_cover_reads_test.exs -- "the runtime packages read only variables an extension's config_keys declares"

## 5. Moved behaviour

- [x] 5.1 Move the rehearsal export into the kernel, with the app, repo and Ash domains from configuration, the secrets and env file paths from `/etc/<product>`, the recipient from `LAGRANGE_REHEARSAL_RECIPIENT`, and Axonn's scan for production secrets in the export kept. Declare hosting's `reencrypt_credentials` rewrite; a product's own rewrites use the same `rehearsal_rewrites/0`. Verify `platform/FR-229/S1`. Oracle: without the rewrite, the export decrypts under the production key; an export holding a value from the env file fails the scan. Done: rehearsal_rewrite_test.exs passes; the export moved to Lagrange.Platform.Release.RehearsalExport with the leak scan, /etc/<product> paths and the repo's app domains (SCR-002), and its tests came with it.
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/extension.ex -- rehearsal_rewrites/0 returned []
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/rehearsal_rewrite_test.exs -- "the exported credential opens under the rehearsal key and not the production key"
- [x] 5.2 Add `rename_workers` to setup and the kernel's boot (design D10). Verify `platform/FR-230/S1`. Oracle: without the rewrite, the job is discarded for an unknown worker. Done: renamed_workers_test.exs passes; setup's rename_workers step already existed, the kernel's boot/0 now runs it too.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_kernel.ex -- boot no longer calls rename_workers
  Caught-by: packages/lagrange_kernel/test/lagrange/renamed_workers_test.exs -- "boot points an available job at the current module and the queue completes it"
- [x] 5.3 Move the hosting port adapter into hosting as the default. Verify `platform/FR-231/S1`. Oracle: without the default, the resolver raises for an unconfigured port. Done: platform_port_test.exs passes; Workspace resolves to Lagrange.Hosting.PlatformPort when hosting is registered and no hooks: [hosting:] is set.
  Fault-injection: packages/lagrange_model_access/lib/lagrange/model_access/platform_ports/workspace.ex -- the default resolved to Unhosted
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/platform_port_test.exs -- "with hosting registered and no port configured, hosting's adapter answers"

## 6. Gates

- [x] 6.1 `mix precommit`, the kernel, web kit, admin kit and hosting suites, and `mix openspec.check` are green. {no-behavior: gate run only}

## 7. Products (after the pin)

- [x] 7.1 Axonn deletes the files proposal.md lists and declares its own seeds in its extension's `setup_steps/0`. Verify that Axonn's suites are green and that the staging `setup:` log lists the same step names as before. {no-behavior: moved to adopt-finished-platform-changes-in-the-products}
