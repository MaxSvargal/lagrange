## Why

A package test that needs a run, a route or a stage has no product to run:
`Lagrange.Engine.Test.FixtureProduct` lives in the engine's `test/support`,
so only the engine's own suite sees it, and it has one route. Hosting's
tests and axonn's route and registry tests each stand up a pipeline of
their own, or lean on the engine's multi-pipeline test registry by accident.
`Generators.run(route: pipeline)` takes the pipeline's first route even when
that route is parked and starts no stage.

## What Changes

- `Lagrange.Engine.Test.FixtureProduct` moves to the engine's `lib/` (test
  env only), with a registry naming it alone,
  `Lagrange.Engine.Test.FixtureProduct.Pipelines`.
- Its routes: `:report` (starts at the writer), `:signing` (starts at the
  signer) and `:imported` (parked, starts no stage).
- `Generators.run(route: pipeline)` takes the pipeline's first unparked route.
- Hosting's test config registers the fixture registry and the platform's
  engine ports, so `given: [:run]` works in a hosting test.

## Non-Goals

- Growing `second_product`: `testing/FR-056/S1` pins it to `lagrange_app`
  and the kit.
- Passes, escalation and a sandbox stage: no package test asks for them.
- Folding `test_kit_web`'s `SignOff` fixture in: its derived-surface keys and
  its discard gate are that package's own.
- Rewriting axonn's tests: proven on scratch copies only.

## Capabilities

### New Capabilities

### Modified Capabilities
- `testing`: a package test runs the shipped fixture product (new
  `testing/FR-312`).

## Impact

- `packages/lagrange_engine/lib/lagrange/test_kit/fixture_product.ex`,
  `generators.ex`.
- `packages/lagrange_hosting/config/config.exs` (test block).

## Consumers

- axonn: `apps/axonn/test/axonn/pipeline/routes_test.exs`,
  `apps/axonn/test/axonn/pipelines_test.exs`.
- Lagrange's engine and hosting suites.

Cost: about 30 lines over the moved fixture.
Escape hatch: a package names its own registry under
`config :lagrange_engine, Lagrange.Engine, pipelines:`.
