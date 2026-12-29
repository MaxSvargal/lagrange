## 1. Kit assets (`platform/FR-321`, `platform/FR-331`)

- [x] 1.1 Write `platform/FR-321/S1` first in `packages/lagrange_web_kit/test/mix/tasks/lagrange_web_kit_sources_test.exs` over a fixture umbrella and a fixture framework clone. It checks the Assumption that a root config sees a child's dependency path. If it does not, take design D1's fallback through the root pin's entry and write that form into S1. Verify S1 with `LAGRANGE_PATH` set and unset. Oracle: S1 fails when the config builds the path from `System.get_env("LAGRANGE_PATH")` with no default and the variable is unset. {tokens: 20000}
  Verify: `cd packages/lagrange_web_kit && mix test test/mix/tasks/lagrange_web_kit_sources_test.exs` S1 passes; it reads the fixture umbrella's root config in a fresh `elixir` with `LAGRANGE_PATH` naming the clone and with it unset. The Assumption holds: the root config sees the child's dependency path, so D1's fallback is not needed.
  Fault-injection: packages/lagrange_web_kit/test/mix/tasks/lagrange_web_kit_sources_test.exs -- the fixture config built the alias from `System.get_env("LAGRANGE_PATH")` with no default
  Caught-by: packages/lagrange_web_kit/test/mix/tasks/lagrange_web_kit_sources_test.exs -- "the alias follows the checkout" (unset run named `/packages/lagrange_web_kit/assets`)
- [x] 1.2 Write `platform/FR-321/S2` and `S3` first in the same file. They are red while no `lagrange_web_kit.sources` task exists. Then add `Mix.Tasks.LagrangeWebKit.Sources`, which picks dependencies by template content and writes only on a change (design D1). Verify S2 and S3. Oracle: S2 fails when every Lagrange dependency gets a line; S3 fails when the file is written on every run. {tokens: 25000}
  Verify: `cd packages/lagrange_web_kit && mix test test/mix/tasks/lagrange_web_kit_sources_test.exs` 3 of 3; the task runs in a fresh `elixir` inside the fixture app, as `mix` runs it from an alias.
  Fault-injection: packages/lagrange_web_kit/lib/mix/tasks/lagrange_web_kit.sources.ex -- `templates?(Path.join(path, "lib"))` became `true`
  Caught-by: packages/lagrange_web_kit/test/mix/tasks/lagrange_web_kit_sources_test.exs -- "the sources file names each templated dependency"
  Fault-injection: packages/lagrange_web_kit/lib/mix/tasks/lagrange_web_kit.sources.ex -- removed the `{:ok, ^content} -> :ok` clause of write/2
  Caught-by: packages/lagrange_web_kit/test/mix/tasks/lagrange_web_kit_sources_test.exs -- "an unchanged file is not rewritten"
- [x] 1.3 After 1.2, write `platform/FR-321/S4` first in `packages/lagrange_web_kit/test/mix/tasks/lagrange_web_kit_upgrade_test.exs`, red while the upgrade leaves `app.css` alone. Then make `lagrange_web_kit.upgrade` add the import, the ignore line and the alias step, each once. Verify S4 and the file's existing tests. Oracle: S4's second run fails when the import is added without checking for an existing one. {tokens: 20000}
  Verify: `cd packages/lagrange_web_kit && mix test test/mix/tasks/lagrange_web_kit_upgrade_test.exs` S4 and FR-417/S1, S2, S4 pass. FR-417/S3 ("a second run writes no file") and `agent_cursors_upgrade_test.exs` fail on the base ca862c15d alone as well. The step is keyed to f7f6ed7b and wires only a product that has an `app.css`.
  Fault-injection: packages/lagrange_web_kit/lib/mix/tasks/lagrange_web_kit.upgrade.ex -- add_import/1 inserted the import without the `String.contains?(css, "lagrange_sources.css")` check
  Caught-by: packages/lagrange_web_kit/test/mix/tasks/lagrange_web_kit_upgrade_test.exs -- "the upgrade wires the sources file once"
- [x] 1.4 Write `platform/FR-331/S1` to `S3` first in `packages/lagrange_kernel/test/lagrange/product/wiring_test.exs`, red while Wiring reads only `lagrange.exs` uses. Then add the config and stylesheet clauses (design D2). Verify S1 to S3, the Wiring suite, and `platform/FR-079/S1` on a fresh starter. Oracle: S2 passes when stylesheets are skipped, unless the clause reads `assets/**/*.css`. {tokens: 20000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/product/wiring_test.exs` 28 of 28, with FR-331/S1 to S3 and `platform/FR-079/S1` on a fresh starter. A config line that an import finding already names gets no second finding. S2's "`mix compile` still exits 0" holds by construction: no build step calls `Wiring.findings/1`.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/wiring.ex -- path_forms/1 returned the config findings only, skipping stylesheets
  Caught-by: packages/lagrange_kernel/test/lagrange/product/wiring_test.exs -- "a stylesheet source into the checkout is named"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/wiring.ex -- the config clause dropped `text =~ "LAGRANGE_PATH"`
  Caught-by: packages/lagrange_kernel/test/lagrange/product/wiring_test.exs -- "a config read of the variable is named"

## 2. Layers (`platform/FR-329`, `platform/FR-330`)

- [x] 2.1 Write `platform/FR-329/S1` to `S3` first in `packages/lagrange_kernel/test/mix/tasks/lagrange_rollback_test.exs` on the test database, red while neither task exists. Then add `Mix.Tasks.Lagrange.Rollback` and `Mix.Tasks.Lagrange.Migrations` beside `Mix.Tasks.Lagrange.Migrate` (design D3). Verify S1 to S3 and `platform/FR-047/S2`. Oracle: S1 fails when the paths are only the product's `priv/repo/migrations`. {tokens: 30000}
  Verify: `cd packages/lagrange_kernel && mix test test/mix/tasks/lagrange_rollback_test.exs` 3 of 3, red first while neither task existed. The fixture product is an app on a tmp code path with its own `priv/repo/migrations`; its framework layer is a fixture extension's `migrations_path`, because the kernel's real newest migration cannot be reverted on the shared test database. `platform/FR-047/S2` holds on the test database: S2 finds every file of every real kernel layer listed `up` by name. Paths `paths/1` returns that are not directories are left out, since `ecto.*` refuses a missing directory. The tasks call `Mix.Task.rerun`, so a second call in one session runs again.
  Fault-injection: packages/lagrange_kernel/lib/mix/tasks/lagrange.migrations.ex -- ecto_args/1 passed only the product's `priv/repo/migrations`
  Caught-by: packages/lagrange_kernel/test/mix/tasks/lagrange_rollback_test.exs -- "a rollback reaches a framework migration", "the listing names every layer's migrations"
  Fault-injection: packages/lagrange_kernel/lib/mix/tasks/lagrange.migrations.ex -- ecto_args/1 added the layer list even when the caller gave `--migrations-path`
  Caught-by: packages/lagrange_kernel/test/mix/tasks/lagrange_rollback_test.exs -- "a given path replaces the list"
- [x] 2.2 Write `platform/FR-330/S1` to `S3` first in `packages/lagrange_kernel/test/mix/tasks/lagrange_codegen_test.exs` over a fixture product, a fixture extension with no migrations, and a fixture clone. They are red while no task exists. Then add `Mix.Tasks.Lagrange.Codegen` (design D3). Verify S1 to S3. Oracle: S2 fails when a layer under `deps/` runs without `--check`; S1 fails when the extension's domains are dropped. {tokens: 35000}
  Verify: `cd packages/lagrange_kernel && mix test test/mix/tasks/lagrange_codegen_test.exs` 3 of 3 with the real `ash.codegen`. The fixture product is an app on a tmp code path; S2 and S3 point the kernel layer at a fixture `deps/` and a fixture clone with no snapshots, so every kernel resource reads as changed. A fetched layer is checked in a scratch copy of its `priv`, since AshPostgres's `--check` still creates snapshot directories; its drift is reported by package name and does not fail the run, as the product cannot fix it. `mix lagrange.codegen --check` was run once in the kernel's test env: it reaches `ash.codegen` and reports drift against `test_repo`, which has no snapshots there.
  Fault-injection: packages/lagrange_kernel/lib/mix/tasks/lagrange.codegen.ex -- run_layer/3 ran every layer without `--check`
  Caught-by: packages/lagrange_kernel/test/mix/tasks/lagrange_codegen_test.exs -- "a fetched layer is checked, not written"
  Fault-injection: packages/lagrange_kernel/lib/mix/tasks/lagrange.codegen.ex -- joined/1 dropped the domains of extensions with no `migrations_path/0`
  Caught-by: packages/lagrange_kernel/test/mix/tasks/lagrange_codegen_test.exs -- "an extension with no migrations lands in the product layer"

## 3. Releases (`deployment/FR-517`, `hosting/FR-009`)

- [x] 3.1 Write `deployment/FR-517/S1` to `S4` first in `packages/lagrange_kernel/test/lagrange/platform_release_steps_test.exs` over a fixture product release, red while no steps module exists. Then add `Lagrange.Platform.Release.Steps` (design D4). Verify S1 to S4 and `deployment/FR-020/S1`. Oracle: S1 fails when git is read before the variable; S4 fails when the step removes `priv/repo` whole. {tokens: 30000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/platform_release_steps_test.exs` 4 of 4, async. The steps run on a `%Mix.Release{}` over a fixture release tree and a fixture git checkout, not a full `mix release`; `write_commit/2` takes the project root, defaulting to the cwd `mix release` runs in. git runs with `GIT_DIR`, `GIT_WORK_TREE` and `GIT_INDEX_FILE` cleared, so a build under a git hook still reads the project root. `deployment/FR-020/S1` holds through S1: `Lagrange.Platform.Release.commit/1` reads the sha `release.sh` exported.
  Fault-injection: packages/lagrange_kernel/lib/mix/lagrange/release_steps.ex -- write_commit/2 read git before the variable
  Caught-by: packages/lagrange_kernel/test/lagrange/platform_release_steps_test.exs -- "the variable wins over the checkout"
  Fault-injection: packages/lagrange_kernel/lib/mix/lagrange/release_steps.ex -- strip_seeds/1 removed `lib/*/priv/repo` whole
  Caught-by: packages/lagrange_kernel/test/lagrange/platform_release_steps_test.exs -- "only the seeds leave the release"
- [x] 3.2 After 3.1, write `deployment/FR-517/S5` first in `packages/lagrange_host/test/release_starter_commit_test.exs` over a starter written by `lagrange_kernel.install` into a temporary git repository, red while the starter declares no release. Then add the release to `packages/lagrange_kernel/priv/templates/starter/mix.exs`, the installer's notice for a release that lacks a step, and a README line. Verify S5 and `lagrange_kernel_install_test.exs`. Oracle: S5 fails when the starter's release omits `write_commit/1`. {tokens: 30000}
  Verify: release_starter_commit_test.exs 1/1 (S5): the kernel's starter mix.exs, in a real git checkout, through release.sh build with a stub mix that applies the release's declared steps; lagrange_kernel_install_test.exs 8/10, both new cases green, the two red cases fail on base ca862c15d too; platform_starter_output_test.exs green after re-recording the starter goldens. The starter is the installer's template on disk, since lagrange_host cannot load the installer.
  Fault-injection: packages/lagrange_kernel/priv/templates/starter/mix.exs -- write_commit/1 removed from the starter's release; then the release removed whole
  Caught-by: packages/lagrange_host/test/release_starter_commit_test.exs -- "a starter product passes the host's commit check", red both times ("the release names , not <sha>"; the stub finds no steps)
- [x] 3.3 Write `hosting/FR-009/S1` and `S2` first in `packages/lagrange_hosting/test/lagrange/hosting/release_boot_test.exs` and `packages/lagrange_hosting/test/mix/tasks/lagrange_hosting_install_test.exs`, red while no `Lagrange.Hosting.Release` exists. Then move Axonn's `write_sandbox_boot/1` and `root_relative/1` into `Lagrange.Hosting.Release.sandbox_boot/1`, and make `lagrange_hosting.install` add the step. Verify S1, S2 and the install test's existing cases. Oracle: S1 fails when a path keeps `$RELEASE_LIB/`. {tokens: 25000}
  Verify: release_boot_test.exs 1/1 (S1) over Mix.Release.from_config! of the hosting project with an app installed beside OTP's, so RELEASE_LIB is OTP's lib as on a host; lagrange_hosting_install_test.exs: S2 and the no-steps notice case green; the existing "registers hosting" case fails on base ca862c15d too (empty product.ex diff). api.snapshot rewritten for kernel (2.1-3.1 modules) and hosting.
  Fault-injection: packages/lagrange_hosting/lib/mix/lagrange/hosting_release.ex -- sandbox_boot keeps each {:path, _} as systools wrote it
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/release_boot_test.exs -- "the boot file starts the two base applications" (S1 red, "$RELEASE_LIB/kernel-.../ebin")
  Fault-injection: packages/lagrange_hosting/lib/mix/tasks/lagrange_hosting.install.ex -- the installer without its once-guard; then the base installer
  Caught-by: packages/lagrange_hosting/test/mix/tasks/lagrange_hosting_install_test.exs -- "the install step adds the sandbox boot once" (S2 red, mix.exs changed on the second run); on base S2 and the notice case red

## 4. Prod config env (`testing/FR-1463`)

- [x] 4.1 Write `testing/FR-1463/S2` and `S3` first in `packages/lagrange_kernel/test/lagrange/product/names_test.exs`, red while `example_env/2` does not exist. Then read `example:` in `Lagrange.Product.Names` (add it to `@reads`), add `example_env/2`, and declare `example:` on the kernel rows of design D5. Verify S2, S3 and `runtime_config_test.exs`. Oracle: S3 fails when rows are read from every package rather than from the product's registered extensions. {tokens: 25000}
  Verify: names_test.exs 5/5 (S2, S3, and example: dropped by Names.schema/1) and runtime_config_test.exs 8/8 green. Kernel rows with example:: LAGRANGE_BASE_URL, LAGRANGE_IDENTITY_FROM, LAGRANGE_SECRET_KEY (32 bytes Base64), DATABASE_URL; the deidentification and token keys take the 64-character placeholder. S3's unregistered fixture declares SANDBOX_CREDENTIAL_KEY, since the kernel's suite cannot load hosting.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/names.ex -- example_env reads the rows of every loaded module with config_keys/0
  Caught-by: packages/lagrange_kernel/test/lagrange/product/names_test.exs -- "a row the product does not register is absent" (S3 and S2 red)
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/names.ex -- example_env ignores example:
  Caught-by: packages/lagrange_kernel/test/lagrange/product/names_test.exs -- "a new required row arrives in the map" (S2 red)
- [x] 4.2 After 4.1, write `testing/FR-1463/S1` first in `packages/lagrange_hosting/test/lagrange/hosting/prod_example_env_test.exs` over a fixture product that registers hosting and every extension in its dependencies (design D5). Then declare `example:` on every row it reports, in each package. Verify S1, and that each touched package's suite passes. Oracle: S1 fails when the placeholder alone is used for `LAGRANGE_SECRET_KEY`. {tokens: 30000}
  Verify: prod_example_env_test.exs 1/1 (S1) over a product registering hosting, model access, storage and billing (engine and observability run always); S1 also checks LAGRANGE_SECRET_KEY with Secrets.Key.check/1 and SANDBOX_CREDENTIAL_KEY as 32 Base64 bytes. example: added on LAGRANGE_TENANT_DB_HOST (both rows), LAGRANGE_TENANT_DB_PORT and SANDBOX_CREDENTIAL_KEY in hosting and model access. The touched modules' tests ran, not whole suites (the brief bans full suites): hosting sandbox_settings, variable_names, extension 26/26; model_access credential_key_check, extension_contract 18/18; kernel config_keys and playbook tests 11/11.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_kernel.ex -- example: removed from the kernel's LAGRANGE_SECRET_KEY row, so the placeholder alone is used; also the base, with no example: on the hosting rows
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/prod_example_env_test.exs -- "every framework row is satisfied" (S1 red both times: Secrets.Key.check/1 is not :ok; String.to_integer/1 raises on the port)

## 5. Products (after the pin moves past groups 1 to 4)

- [ ] 5.1 {later: adopt-finished-platform-changes-in-the-products} Reelsberry: replace the three `LAGRANGE_PATH` reads in `config/config.exs` with `Mix.Project.deps_paths()` lookups, and take its release steps from the kernel, deleting `write_commit/1`. Run `mix lagrange_web_kit.upgrade` and `mix lagrange_web_kit.sources`. Verify that `Lagrange.Product.Wiring.findings/1` names nothing in `config/` or `assets/`, that `mix assets.build` exits 0, that `mix release` writes `COMMIT`, and that `mix precommit` exits 0. {no-behavior: product adoption graded by FR-321, FR-331 and FR-517} {tokens: 25000} {tier: standard}
- [ ] 5.2 {later: adopt-finished-platform-changes-in-the-products} After 5.1, Axonn, in two parts. {tier: standard}
  - Delete:
    - the `lagrange` binding and its uses in `config/config.exs` and `config/dev.exs`;
    - the two `@source` lines;
    - `layered/2` and `codegen_per_layer/1` in `apps/axonn/mix.exs`;
    - `strip_dev_seeds/1`, `write_sandbox_boot/1`, `write_commit/1`, `lagrange_commit/0` and `root_relative/1` in `mix.exs`;
    - the hand framework variables in the three prod config tests.
  - Point the aliases and the steps at the framework's tasks and steps, and pass `example_env(Axonn.Product, :prod)` to `with_env/1`.

  Verify:
  - Wiring names nothing in `config/` or `assets/`;
  - `mix assets.build` exits 0, and the two built CSS files hold the same class set as before;
  - `mix lagrange.migrations` lists the six layers;
  - `mix release` writes `COMMIT` and `bin/start.boot`;
  - the three config tests pass;
  - `mix precommit` exits 0.

  {no-behavior: product adoption graded by FR-321, FR-329, FR-330, FR-517, FR-009 and FR-1463} {tokens: 40000}
- [ ] 5.3 {later: adopt-finished-platform-changes-in-the-products} After 5.2, Axonn: build a release with `LAGRANGE_RELEASE_COMMIT` set to a sha other than HEAD (design D4). Verify the release holds no `LAGRANGE_COMMIT` file, its `COMMIT` holds the variable's sha, `git grep -n 'LAGRANGE_COMMIT\b\|lagrange_commit' -- mix.exs` prints nothing, and with the variable unset `COMMIT` holds HEAD. {no-behavior: product adoption graded by FR-517} {tokens: 8000} {tier: standard}

## 6. Gates

- [x] 6.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate ship-kit-assets-migrations-and-release-steps --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 15000}
  Verify: `mix precommit` green on base main 87c0b9f6c (boundary.packages an overload red that passed on its rerun); `mix gatehouse.openspec.ids` 0 collisions; `mix openspec.check` and `openspec validate --strict` exit 0. The gate fixes: the web kit upgrade globs build `apps/*` with Path.join, and the sources task keys child apps by their known atoms and finds `~H` by a regex.
