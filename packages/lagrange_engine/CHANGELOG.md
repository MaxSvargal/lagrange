# Changelog

## Unreleased

- A product that registers no pipeline boots without config:
  `Lagrange.Engine.Roles.Model.Guard`'s `verify_at_boot?` defaults to
  whether any pipeline is registered, and `Lagrange.Engine.StageRunner`'s
  `concurrency`, `renew_ms` and `await_ms` default to 4, 30_000 and 0.
- `Lagrange.Engine.Test.Case` is public API, in `api.snapshot`.
- `Lagrange.Deliverables` is a Spark DSL with the same syntax. A declaration
  that names a flow twice, a deliverable twice, or a `Lagrange.Engine.Flow`
  module whose artifacts or start form lack a declared type or placeholder
  fails to compile.
- `Lagrange.Engine.Flow` is the one DSL entry point. `use
  Lagrange.Engine.Pipeline.Dsl` still compiles, through `Flow`, with a
  deprecation warning; it is removed in the next release.
- The stop-grace boot message names the keys and no longer prints their
  values.

- `Lagrange.Engine.Kernel` holds the engine's queues and crontab;
  `Lagrange.Engine.Config.jobs/0` reads them from it for one pin
  (`platform/FR-072`).

- The examples formatter fails a run on a test key two modules hold under
  `LAGRANGE_PREPUSH` as well as `AXONN_PREPUSH`.
- The coverage formatter reads `LAGRANGE_ENGINE_TEST_COVERAGE`, else
  `AXONN_ENGINE_TEST_COVERAGE`, for this release (`testing/FR-292`).

### Breaking

- Span and event names are `lagrange.*`: `lagrange.flow.<flow>.run`,
  `lagrange.flow.<flow>.step.<step>`, `lagrange.model.delegated_cli` and
  `lagrange.wall` replace their `axonn.*` names in this release; a query or
  trigger filtering on a span name needs the new one (`observability/FR-011`).
- Span attributes are `lagrange.*`. For this release the exporter also writes
  each one under its `axonn.*` name, so attribute queries keep working while
  they move.

## 0.1.0

### Breaking

- The pipeline DSL's `lifecycle survivors` option is gone, with
  `Lagrange.Engine.Pipelines.survivors/0`: no pipeline set it, and a
  suspension releases every waiting job of the run.
- `Lagrange.Engine.ProjectPlan`, `Lagrange.Engine.ProjectPlan.Shape` and
  `Lagrange.Engine.ProjectPlan.Steps` are gone from the engine, with
  `apply_changes/2`, `reasons/0`, `collected_key/1`, `contract_shape/0`,
  `digest/1`, `dropped?/1`, `empty/0`, `items?/1`, `key_for_path/1`,
  `normalise/1`, `parts/0`, `contract_entry/0`, `contract_entry/1`,
  `instruction/1`, `line/1`, `normalise/2`, `put/2` and the `Lagrange.Engine`
  code interface `revise_plan`, `latest_plan`, `plan_history` and `get_plan`:
  a project plan is a product's resource (`platform/FR-057`).
- `Lagrange.Engine.Roles.PromptSections.with_build/2` is `with_items/2`, and
  `with_direction/2` is `with_choice/2`.
- `Lagrange.Engine.Explain.write/0` is `write/1`, taking the root of the
  project whose pipelines it documents, and `root/0` is gone: the pages
  belong to that project, not to the Lagrange checkout.
