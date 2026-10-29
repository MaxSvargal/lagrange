## 1. Ship the generators

- [x] 1.1 Move `GeneratorRows` and the engine generators into `packages/lagrange_engine/lib/lagrange/test_kit/` (test env only) as `Lagrange.Engine.Test.Generators`; `project/1` builds the `:project` given name, `run/1` defaults to the first declared route and takes `stage:`, `created_at/2` uses the Run's repo. Verify: the engine suite passes.
  - Decided 2026-10-29: `run/1`'s `route:` takes a pipeline name too, starting its first sorted route, so a product whose routes live under one pipeline need not know the route name.
  - Decided 2026-10-29: the old `Generators.Projects` builder becomes the engine's `:project` given name; the re-export shims `Generators.Accounts` and `Generators.Tenancy` stay in the engine's `test/support`.
- [x] 1.2 Ship `Lagrange.Hosting.Test.Generators` in `packages/lagrange_hosting/lib/lagrange/test_kit/` (test env only): `project/1`, `environment/1`, `artifact/1`, `deployment/1`. Verify: test keyed `testing/FR-310/S1` in `packages/lagrange_hosting/test/lagrange/test_kit/given_names_test.exs`; oracle: the deployment's state after each named step.
  - Decided 2026-10-29: no network allowlist default (axonn reads `:axonn`'s); the attribute default applies. `template_name` defaults to the stack's name; axonn's blank-name trim is product input handling and stays there.
  - Decided 2026-10-29: with no registered stack `environment/1` raises naming the config key; `fake-sandbox-mechanism` adds the fallback.
  - Fault-injection: packages/lagrange_kernel/test/support/test_kit/context.ex -- sort packages by descending closure size, so the engine's `:project` overrides hosting's
  - Caught-by: packages/lagrange_hosting/test/lagrange/test_kit/given_names_test.exs:15 -- the hosting project wins over the engine's

## 2. Register the names

- [x] 2.1 `Lagrange.TestKit.Context.names/0` merges the built-ins, each loaded package's `lagrange_given` app env ordered by dependency closure, then the product's config; the engine and hosting set `lagrange_given` in `mix.exs` in `:test` only. Verify: tests keyed `testing/FR-024/S1`, `testing/FR-310/S1`-`S3`; oracle: which builder's record lands in the context.
  - Fault-injection: packages/lagrange_kernel/test/support/test_kit/context.ex -- merge the product's names before the packages'
  - Caught-by: packages/lagrange_engine/test/lagrange/test_kit/given_names_test.exs:30 -- a product's name wins over the package's
  - Decided 2026-10-29: `testing/FR-024/S1` is linked by the engine test and leaves `ops/baselines/unlinked_scenarios.baseline`.

## 3. Migrate Lagrange's callers

- [x] 3.1 `Generators.Engine.*` and `Generators.Projects.project/1` become `Generators.*` in 61 files (engine, admin_kit, model_access); `test/support/generators/{engine,projects}.ex` are deleted. Verify: the engine, admin_kit and model_access suites compile and pass.
  - Suites 2026-10-30 on lane/kit-gen after merging main c8d0cdf1, one at a time with `--max-cases 4`: kernel 753/753, engine 679/681, hosting 324/326 (46 excluded), admin_kit 162/162, model_access 667/667. The two engine failures (`LetTheKitDriveStages.LeftRunningTest`, `NextTestTest`: `StageRunner` at capacity from a neighbouring test) pass alone (4/4). Hosting's two `HostPlaybookTest` failures read `test/fixtures/lagrange_site.yml`, which main does not track: pre-existing, out of scope.

## 4. Docs

- [x] 4.1 Engine `@surface` rows for `Generators.run/1` and `project/1`; `docs/agents/testing-fixtures.md` and the P8 row of `testing-practices.md`; usage-rules entries in the engine and hosting; CHANGELOG Unreleased in kernel, engine and hosting. Verify: `mix precommit` (package_surface) passes.
  - Decided 2026-10-30: the generators are named as `Generators.<fun>/<arity>` in the engine and hosting usage rules (`new_exports`); `api.snapshot`, `surface.baseline` and the kit README table are regenerated. `Registry.derive_stack/0` moves from `dead` to `own-package`.

## 5. Prove it on axonn

- [x] 5.1 Rewrite three axonn D files in a scratch copy onto the shipped tools and record the line counts. Verify: the counts below.
  - Scratch copies: `scratchpad/c1-rewrites/` of this lane (not runnable against axonn's pin; the product adopts the tools in its own change).
  - `apps/axonn/test/axonn/studio/deployment_read_test.exs`: 82 → 36 lines (`given: [:deployment]` replaces the project, two environments, artifact and deployment chain).
  - `apps/axonn/test/axonn/hosting/owner_check_test.exs`: 90 → 47 lines (`given: [:deployment]` plus a second `:scope` replace `owner/1` and `deployment/1`).
  - `apps/axonn/test/axonn/engine/compactable_runs_test.exs`: 71 → 51 lines (`given: [:run, scope: :platform_admin]`).
  - Decided 2026-10-29: `deployment_read` used a `:production` environment and a `:restart` tier only as fixture values its assertions never read, so the default `:development`/`:reload` deployment serves.
