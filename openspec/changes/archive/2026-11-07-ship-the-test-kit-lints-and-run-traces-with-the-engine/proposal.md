## Why

`lagrange_engine` ships the examples lints as functions
(`Lagrange.Examples.Lint`, `Tautology`, `RunsLint`) and the engine's
coverage formatter. The tasks that run them live in axonn's
`apps/axonn/dev/test_kit/`, so `packages/lagrange_engine/surface.baseline`
marks `Lagrange.Examples.Lint` dead and Lagrange's
`docs/agents/testing-pipelines.md` calls `lint.examples` and
`lint.tautology` "axonn's gates". A second product that declares
`examples` has the rules (`verification/FR-006`, `FR-009`, `FR-019`) and no
way to run them.

Axonn's copy of the coverage task is broken. `engine.test.coverage.ex`
sets `AXONN_ENGINE_TEST_COVERAGE`, and the formatter now reads only
`LAGRANGE_ENGINE_TEST_COVERAGE`
(`packages/lagrange_engine/lib/lagrange/test_kit/coverage_formatter.ex:48`;
the fallback ended per `testing/FR-292`). `mix engine.test.coverage
--pipeline X` in axonn prints nothing for `X`, and no test notices.

`lint.untested_actions` (`testing/FR-077`) needs only Ash introspection,
and every Ash product has write actions. `axonn.run.trace` and the engine
half of `axonn.run.timeline` read only engine tables, which Reelsberry's
runs write too.

Design D1 of `move-the-openspec-process-tasks-into-gatehouse-openspec`
holds the verdict for every file of axonn's `dev/`. This change takes the
seven rows marked "second draft".

## What Changes

- `lagrange_engine` ships `lagrange.engine.lint.examples`,
  `lagrange.engine.lint.tautology`, `lagrange.engine.lint.max_runs`,
  `lagrange.engine.test.coverage`, `lagrange.engine.run.trace` and
  `lagrange.engine.run.timeline`.
- `lagrange_test_kit` ships `lagrange_test_kit.untested_actions`.
- Each task takes its paths and ceilings as flags, with defaults derived
  from the Mix project: the project's apps, their `ash_domains`, and
  `lib/` and `test/` under each app. None names a product.
- The coverage task sets the variable the formatter reads.
- The timeline takes product spans from modules a product configures.
- `verification/FR-019` stops naming axonn's `AXONN_PROPERTY_RUNS`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `FR-019` names the profile's config key; one
  requirement for the lints in any product.
- `engine`: three requirements for the coverage task, the trace and the
  timeline.

## Impact

- `packages/lagrange_engine`: six Mix tasks and one behaviour,
  `Lagrange.Engine.Timeline.Source`; `surface.baseline` loses the `dead`
  marks on `Lagrange.Examples.Lint`.
- `packages/lagrange_test_kit`: one Mix task.
- Lagrange `docs/agents/testing-pipelines.md`.
- axonn: its copies go in its change `move-dev-tooling-to-the-platform`.

## Consumers

- axonn: `apps/axonn/dev/test_kit/mix_tasks/lint.examples.ex` and the six
  other files run in its precommit and debugging docs today.
- Reelsberry: runs engine runs (`apps/reelsberry/lib/reelsberry/deliverables/name.ex`)
  and has Ash write actions; it gains the trace, the timeline and the
  untested-actions count.
- RESHER: gains `lagrange_test_kit.untested_actions` when it adopts the
  test kit. It runs no engine, so the engine tasks do not serve it.

Cost: seven Mix tasks moved (756 lines), one behaviour with one callback.
Escape hatch: every task is opt-in by a gate entry, and a product keeps its
own task under another name.
