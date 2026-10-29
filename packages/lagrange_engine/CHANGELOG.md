# Changelog

## Unreleased

- The stop-grace boot message names the keys and no longer prints their
  values.

- `Lagrange.Engine.Kernel` holds the engine's queues and crontab;
  `Lagrange.Engine.Config.jobs/0` reads them from it for one pin
  (`platform/FR-072`).

- The examples formatter fails a run on a test key two modules hold under
  `LAGRANGE_PREPUSH` as well as `AXONN_PREPUSH`.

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
