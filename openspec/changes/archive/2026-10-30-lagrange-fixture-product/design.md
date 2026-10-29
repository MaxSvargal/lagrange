## Context

The engine resolves pipelines through the registry named under
`config :lagrange_engine, Lagrange.Engine, pipelines:`. A path dependency
compiled with `env: Mix.env()` brings its `test/support` into a dependent's
test build, so hosting's tests could already see the engine's
multi-pipeline test registry, by accident and with `:echo` as default.

## Goals / Non-Goals

**Goals:** one neutral product any package test can run, with a route that
starts at the first role, one that starts later, and one parked.

**Non-Goals:** see proposal.md.

## Decisions

- **Ship in engine `lib/`, test env only**, as the generators are: the
  engine owns the pipeline DSL, so its fixture lives beside it.
- **A single-pipeline registry**, so a package with no pipeline of its own
  names one module and its runs default to `:fixture`.
- **The second route is `:signing`**, not `:sign_off`: `test_kit_web`'s
  `SignOff` pipeline owns `:sign_off`.
- **`route_inputs/1` skips parked routes** when handed a pipeline name; a
  parked route has no starting stage to admit a run at.
- **Neutral words only**: `testing/FR-007` keeps builder vocabulary out of
  package tests.

## Reuse record

- `Lagrange.Engine.Registry`: the registry, reused.
- `Lagrange.Engine.Pipelines.routes/1`: the parked filter reads it.
- `second_product`: rejected, see proposal.md.

## Enforcement

- Tests keyed `testing/FR-312/S1`–`S2` in
  `packages/lagrange_engine/test/lagrange/test_kit/fixture_product_test.exs`
  and `S3` in
  `packages/lagrange_hosting/test/lagrange/test_kit/fixture_product_test.exs`.

## Risks / Trade-offs

- **Hosting's test config now names engine ports.** A port module renamed
  in `lagrange_model_access` breaks hosting's test build, not only
  admin_kit's.
