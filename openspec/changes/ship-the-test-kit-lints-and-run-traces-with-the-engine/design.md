## Context

The verdict for every file of axonn's `apps/axonn/dev/` is design D1 of
`move-the-openspec-process-tasks-into-gatehouse-openspec`. This change
takes the rows it marks "second draft". All seven wrap code the platform
already ships, so the move adds tasks, not logic.

## Goals / Non-Goals

**Goals:**

- A product that declares `examples`, has Ash write actions or runs engine
  runs gets the tasks from its pin.
- `--pipeline` reaches the coverage formatter again.

**Non-Goals:**

- New lint rules. The rules are `verification/FR-006`, `FR-009`, `FR-019`
  and `testing/FR-077`, unchanged apart from `FR-019`'s variable name.
- The admin's run swimlanes (`admin-console/FR-060`). The timeline task is
  the same data printed in a terminal, for a headless session.

## Decisions

### D1. Verdicts taken here

| File under `apps/axonn/dev/` | Lines | To | Coupling removed |
|---|---|---|---|
| `test_kit/mix_tasks/lint.examples.ex` | 106 | `lagrange_engine` | `Lagrange.Config.ash_domains(:axonn)`; `apps/axonn/untested.ceiling`; the companion glob `apps/*/test/**/*_examples_test.exs` |
| `test_kit/mix_tasks/lint.tautology.ex` | 47 | `lagrange_engine` | the globs `apps/*/lib/**/*.ex` and `apps/*/test/**/*_examples_test.exs` |
| `test_kit/mix_tasks/lint.max_runs.ex` | 56 | `lagrange_engine` | `apps/axonn/max_runs.ceiling`; the glob `{apps,packages}/*/test/**/*.exs` |
| `test_kit/mix_tasks/lint.untested_actions.ex` | 160 | `lagrange_test_kit` | `:axonn`; the `apps/` prefix; `apps/axonn/untested_actions.ceiling` |
| `test_kit/mix/engine.test.coverage.ex` | 36 | `lagrange_engine` | the stale `AXONN_ENGINE_TEST_COVERAGE` |
| `mix_tasks/axonn.run.trace.ex` | 169 | `lagrange_engine` | `Axonn.Repo` |
| `mix_tasks/axonn.run.timeline.ex` | 182 | `lagrange_engine`, engine spans only | `Axonn.Repo`; the `design_references` and `design_variants` spans, which stay in axonn as a source module |

### D2. Paths are flags with project defaults, not a config key

Each task reads the Mix project it runs in: the apps of an umbrella (or
the project itself), each app's `ash_domains`, and each app's `lib/` and
`test/`. A ceiling is a `--ceiling <path>` flag; with none the task prints
its count and passes. A product names its paths in its gate entry, as
Reelsberry's `.gatehouse.exs` already does for `gatehouse` steps.

Rejected: a `config :lagrange_engine, :lints` key. It would add a package
config surface for values only a gate list reads.

### D3. Package placement

`gatehouse` cannot depend on `lagrange_engine`, and the three examples
lints need `Lagrange.Examples`, so they go to `lagrange_engine`.
`untested_actions` reads only Ash code interfaces, so it goes to
`lagrange_test_kit`, which already depends on Ash and which RESHER will
adopt without the engine. Task names take the package prefix, as
`lagrange.engine.flow_steps` does.

### D4. Product spans through a behaviour

`Lagrange.Engine.Timeline.Source` has one callback,
`spans(run_id) :: [%{lane: String.t(), name: String.t(), started_at:
DateTime.t(), ended_at: DateTime.t() | nil}]`. The task merges the engine's
spans with those of every module in `config :lagrange_engine,
Lagrange.Engine.Timeline, sources: [...]`. Axonn keeps its design spans as
one such module. The trace and timeline find the repo from
`AshPostgres.DataLayer.Info.repo/1` of the engine's run resource and start
only it, so Oban does not resume parked runs.

### D5. The coverage fix is a test

The task sets `LAGRANGE_ENGINE_TEST_COVERAGE`. A test runs it over the echo
pipeline and asserts the pipeline's name in the output, so a renamed
variable fails a test rather than printing nothing.

## Risks / Trade-offs

- `engine/spec.md` is 53,253 bytes against a 54,000 row; three
  requirements add about 2,500. The archive raises the row with a reason.
- The trace and the timeline read every tenant's runs through raw SQL. They
  are Mix tasks, absent from a release, and print to the operator who runs
  them; the moduledoc says so.
- `engine/FR-597` to `FR-599` and `verification/FR-1075` came from
  `mix gatehouse.openspec.id_next` on this branch; a parallel lane may
  collide, and `gatehouse.openspec.ids` finds it at merge.
