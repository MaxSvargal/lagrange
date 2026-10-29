## Context

The engine's generators sat in `packages/lagrange_engine/test/support/`,
which a product compiling the engine as a path dependency does compile
(`env: Mix.env()`), but under a namespace the engine's own suite owns and
with a project builder hard-wired to `Lagrange.Platform.Standalone.Project`.
Axonn copied them and swapped the project for `Lagrange.Hosting.Project`.
Hosting had no generators at all. `Lagrange.TestKit.Context` knew only the
built-ins and the product's config.

## Goals / Non-Goals

**Goals:** one copy of each fixture, in the package that owns the
resource, reachable from any product's test env; `given:` names that work
with no product config.

**Non-Goals:** see proposal.md.

## Decisions

- **Ship in `lib/` behind `if Mix.env() == :test`**, as
  `Lagrange.Platform.TestSupport.Generators.*` and the engine's
  `Lagrange.Engine.Test` already do. A product's prod build never compiles
  them.
- **`project/1` resolves through the `:project` given name.** The engine
  cannot know the host's project resource; the context name already says
  which builder wins. Alternative: read `Lagrange.Engine.Workspace.project()`
  and seed it generically. Rejected: `HostProject` is read-forbidden and its
  create action differs per host.
- **Registration through app env, `lagrange_given`.** Same channel as
  `lagrange_extensions` (`Lagrange.PlatformConfig`). Set only when the
  package compiles in `:test`, so prod `.app` files carry nothing.
  Alternative: each product lists every package's names in config.
  Rejected: that is the copy this change removes.
- **Order by dependency closure.** Packages sort by the size of their
  transitive `applications` closure; a package's closure strictly contains
  each dependency's, so hosting's `:project` overrides the engine's. Ties
  break by app name for determinism.
- **`run/1`'s route defaults to the first declared route**
  (`Lagrange.Engine.Routes.names/0`), not `:echo`; a pipeline name takes
  its first route. In the engine's own suite the first route is `:echo`,
  so behaviour there is unchanged. `stage:` sets the starting
  `current_stage` (axonn's runs start at `:planner`).
- **`created_at/2` uses the Run resource's repo**
  (`AshPostgres.DataLayer.Info.repo/2`) instead of
  `Lagrange.Platform.TestRepo`, so a product's repo works.
- **`environment/1` raises when no stack is registered** until
  `fake-sandbox-mechanism` gives it a fallback; no allowlist default (the
  attribute's own default applies).

## Reuse record

- `Lagrange.Engine.Test.Generators.Engine` / `.Projects`
  (`packages/lagrange_engine/test/support/generators/`): moved and merged,
  then deleted.
- `Axonn.TestSupport.Generators.Hosting` and `Axonn.TestSupport.ContextNames`
  (axonn): ported into hosting, less the product-only parts
  (`studio_scope/1`, `publish_targets`, `:axonn` allowlist, `FakeMechanism`).
- `Lagrange.Engine.Test.GeneratorRows`: reused as is, moved to `lib/`.
- `Lagrange.TestKit.Context`: extended, not replaced.
- `Lagrange.PlatformConfig.installed_extensions` app-env pattern: reused
  for `lagrange_given`.
- `Ash.Generator` / `LagrangeTestKit.Seed`: not adopted for these rows;
  they bypass the create actions whose changes (owner derivation, state
  machine) the fixtures must run.

## Enforcement

- Tests keyed `testing/FR-024/S1`, `testing/FR-310/S1`–`S3` in
  `packages/lagrange_engine/test/lagrange/test_kit/given_names_test.exs`
  and `packages/lagrange_hosting/test/lagrange/test_kit/given_names_test.exs`.
- `Ops.KitSurface` (`testing/FR-055`) checks the engine's new `@surface`
  rows have docs and an example.
- The compiler: every former caller of `Generators.Engine.*` compiles
  against the new module or fails.

## Risks / Trade-offs

- **A product's test config that already names `:project`** keeps winning;
  axonn sees no change until it deletes its copies.
- **App env read at call time** over `Application.loaded_applications/0`:
  a package not loaded yet contributes nothing. Mitigation: tests run with
  every dependency loaded.
