## 1. Ship the fixture product

- [x] 1.1 Move `Lagrange.Engine.Test.FixtureProduct` from `packages/lagrange_engine/test/support/fixtures/` to `packages/lagrange_engine/lib/lagrange/test_kit/fixture_product.ex` (test env only) with the routes `:report`, `:signing` and the parked `:imported`, and add `Lagrange.Engine.Test.FixtureProduct.Pipelines`. Verify: test keyed `testing/FR-312/S1` in `packages/lagrange_engine/test/lagrange/test_kit/fixture_product_test.exs`; oracle: each route's start and the registry's route names.
  - Decided 2026-10-30: `second_product` is not grown; `testing/FR-056/S1` pins it to `lagrange_app` and the kit only.
  - Decided 2026-10-30: the second route is `:signing`; `test_kit_web`'s `SignOff` pipeline owns `:sign_off`, and its fixture stays (its derived-surface keys and discard gate are that package's).
  - Decided 2026-10-30: no passes, escalation or sandbox stage: no package test asks for them.

## 2. Runs skip parked routes

- [x] 2.1 `Generators.run(route: pipeline)` takes the pipeline's first unparked route. Verify: test keyed `testing/FR-312/S2`; oracle: `current_stage` per route and `route` for the pipeline name.
  - Fault-injection: packages/lagrange_engine/lib/lagrange/test_kit/generators.ex -- `route_inputs/1` keeps parked routes
  - Caught-by: packages/lagrange_engine/test/lagrange/test_kit/fixture_product_test.exs -- a run on each unparked route starts where the route says

## 3. Hosting runs the fixture

- [x] 3.1 Hosting's test config names `Lagrange.Engine.Test.FixtureProduct.Pipelines` and the platform's engine ports (as admin_kit's does). Verify: test keyed `testing/FR-312/S3` in `packages/lagrange_hosting/test/lagrange/test_kit/fixture_product_test.exs`; oracle: `{run.pipeline, run.route, run.current_stage}`.
  - Decided 2026-10-30: the hosting test asserts the default route, because the engine's `test/support` registry is visible in hosting's test build and an absent `pipelines:` line would otherwise run `:echo`.
  - Fault-injection: packages/lagrange_hosting/config/config.exs -- the `pipelines:` line removed
  - Caught-by: packages/lagrange_hosting/test/lagrange/test_kit/fixture_product_test.exs -- a run takes the fixture's first route and shares the deployment's project

## 4. Docs

- [x] 4.1 Engine usage-rules "Test fixtures" names the fixture, its routes and its registry; `docs/agents/testing-fixtures.md` describes it; engine and hosting CHANGELOG Unreleased. Verify: `mix precommit` passes.

## 5. Suites

- [x] 5.1 Run the packages the move touches. Verify: engine 683/683; hosting 333/335 with `--include machine_global` (the two `HostPlaybookTest` failures need `lagrange_site.yml`, pre-existing on main, not fixed here); admin_kit 162/162; model_access 667/667.

## 6. Prove it on axonn

- [x] 6.1 Rewrite two axonn files in a scratch copy onto the fixture, each run inside Lagrange's suites. Verify: the counts below.
  - Scratch copies: `scratchpad/c6/` of this lane; the product adopts the fixture in its own change.
  - `apps/axonn/test/axonn/pipeline/routes_test.exs`: 143 → 93 lines, 9/9 passing in the engine suite (two axonn-only tests dropped: the tweak escalation and the retired briefer).
  - `apps/axonn/test/axonn/pipelines_test.exs`: 47 → 26 lines, 3/3 passing in the hosting suite (the retired-stage and retired-pipeline tests dropped; the engine's echo fixture covers them).
