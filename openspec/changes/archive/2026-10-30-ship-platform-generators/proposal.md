## Why

The engine's and hosting's test fixtures (projects, threads, runs,
environments, deployments) live in each package's `test/support`, so a
product cannot reach them: axonn keeps its own copies in
`apps/axonn/test/support/generators/{engine,hosting}.ex` and its own
`given:` names in `context_names.ex`, and a new product would copy them
again. Every D/C test file in axonn's research list builds these rows by
hand or through the copies.

## What Changes

- `Lagrange.Engine.Test.Generators` ships in the engine's `lib/` (test env
  only): `project/1`, `thread/1`, `run/1`, `stage/1`, `finished_stage/1`,
  `invocation/1`, `created_at/2`, `run_tool_stage/3`. `GeneratorRows` moves
  with it.
- `Lagrange.Hosting.Test.Generators` ships in hosting's `lib/` (test env
  only): `project/1`, `environment/1`, `artifact/1`, `deployment/1`.
- A package registers `given:` names under its `lagrange_given` app env.
  `Lagrange.TestKit.Context.names/0` merges the built-ins, then each
  package (a package over the packages it depends on), then the product's
  config.
  - engine: `:project` (a standalone project), `:thread`, `:run`;
  - hosting: `:project` (a hosting project), `:environment`,
    `:deployment` (`:building`, `:live`, `:failed`, or `:admitted` with no
    option).
- **BREAKING** (test code only): `Lagrange.Engine.Test.Generators.Engine.*`
  and `Generators.Projects.project/1` are now `Generators.*`. Lagrange's
  own callers move in this change.

## Non-Goals

- The fake sandbox mechanism: `environment/1` takes the registered stack
  and raises when none is registered; `fake-sandbox-mechanism` adds the
  fake it falls back to.
- Product fixtures: axonn's `studio_scope/1`, `publish_targets` and its
  network allowlist default stay in axonn.
- Rewriting axonn's tests: this change proves the tools on scratch copies
  only; the product adopts them in its own change.

## Capabilities

### New Capabilities

### Modified Capabilities
- `testing`: a package brings its own `given:` names, which a product
  overrides (new `testing/FR-310`).

## Impact

- `packages/lagrange_engine/lib/lagrange/test_kit/`, `mix.exs`, its tests'
  callers in engine, admin_kit and model_access.
- `packages/lagrange_hosting/lib/lagrange/test_kit/`, `mix.exs`.
- `packages/lagrange_kernel/test/support/test_kit/context.ex`.
- `docs/agents/testing-fixtures.md`, `testing-practices.md`.

## Consumers

- axonn: `apps/axonn/test/support/generators/hosting.ex`,
  `apps/axonn/test/support/generators/engine.ex` and
  `apps/axonn/test/support/context_names.ex` build these rows today.
- Lagrange's own suites: engine, admin_kit and model_access tests call the
  engine generators (61 files).

Cost: two test-only modules and a merge in `Context.names/0`.
Escape hatch: a product's `config :lagrange_kernel, Lagrange.TestKit.Context,
names:` replaces any package name; a test builds its rows by hand.
