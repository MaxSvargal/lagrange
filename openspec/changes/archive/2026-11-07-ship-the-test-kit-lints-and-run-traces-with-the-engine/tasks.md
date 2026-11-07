## 1. Lints

- [x] 1.1 Port `lint.examples.ex`, `lint.tautology.ex` and `lint.max_runs.ex` from axonn's `apps/axonn/dev/test_kit/mix_tasks/` to `lagrange.engine.lint.*` in `packages/lagrange_engine/lib/mix/tasks/`, with project-derived paths and the `--ceiling` flag; port the message cases of axonn's `test/mix_tasks/gate_fixes_test.exs` and add a fixture umbrella in `packages/lagrange_engine/test/lagrange/test_kit/lints_test.exs`, opening with `# protects: verification/FR-1075, verification/FR-019`; verify `verification/FR-1075/S3` and `verification/FR-019/S1`. Planned fault: keep the `apps/*/test` glob inline; S3's fixture under another root must fail.
  Fault-injection: packages/lagrange_engine/lib/mix/tasks/lagrange.engine.lint.tautology.ex -- the project's apps replaced by a fixed root, `%{lagrange: "packages/lagrange"}`
  Caught-by: packages/lagrange_engine/test/lagrange/test_kit/lints_test.exs:64 -- "the tautology lint finds a check in the companion of an umbrella app"
- [x] 1.2 Drop the `dead` marks on `Lagrange.Examples.Lint` from `packages/lagrange_engine/surface.baseline`; verify `mix gatehouse.surface`.
  {no-behavior: drops the baseline rows of the lint functions the new tasks now call; `mix gatehouse.surface` passes for lagrange_engine}
- [x] 1.3 Port `lint.untested_actions.ex` to `lagrange_test_kit.untested_actions` with the project's apps and domains in place of `:axonn` and `apps/`; port axonn's `test/promoted/test_the_product_through_the_kit/untested_actions_test.exs` to `packages/lagrange_test_kit/test/lagrange_test_kit/untested_actions_test.exs` with `# protects: testing/FR-077, verification/FR-1075`; verify `verification/FR-1075/S1` and `S2` and `testing/FR-077/S1` and `S2`. Planned fault: count read actions; `testing/FR-077/S2` must fail.
  Fault-injection: packages/lagrange_test_kit/lib/mix/tasks/lagrange_test_kit.untested_actions.ex -- `@writes` also holds `:read`
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/untested_actions_test.exs:62 -- "an uncalled read interface is not counted"
- [x] 1.4 Point `docs/agents/testing-pipelines.md` at the package tasks in place of "axonn's gates"; verify `mix gatehouse.doc_rules`.
  {no-behavior: doc lines now name the package tasks; `mix gatehouse.doc_rules` passes}

## 2. Engine tasks

- [x] 2.1 Port `engine.test.coverage.ex` to `lagrange.engine.test.coverage`, setting `LAGRANGE_ENGINE_TEST_COVERAGE`; test in `packages/lagrange_engine/test/lagrange/test_kit/coverage_task_test.exs` with `# protects: engine/FR-597`; verify `engine/FR-597/S1`. Planned fault: set `AXONN_ENGINE_TEST_COVERAGE` as axonn's copy does; S1 must fail.
  Fault-injection: packages/lagrange_engine/lib/mix/tasks/lagrange.engine.test.coverage.ex -- `@variable` set to `AXONN_ENGINE_TEST_COVERAGE`
  Caught-by: packages/lagrange_engine/test/lagrange/test_kit/coverage_task_test.exs:15 -- "a pipeline named with --pipeline is reported with its unreached stage say"
- [x] 2.2 Port `axonn.run.trace.ex` to `lagrange.engine.run.trace` over the run resource's repo; port axonn's `test/mix_tasks/axonn_run_trace_test.exs` to `packages/lagrange_engine/test/lagrange/engine/run_trace_task_test.exs` with `# protects: engine/FR-598`; verify `engine/FR-598/S1` and `S2`. Planned fault: start the engine application in place of the repo; S2 must fail.
  Fault-injection: packages/lagrange_engine/lib/mix/tasks/lagrange.engine.run.trace.ex -- `start_repo/0` also runs `Application.ensure_all_started(:oban, :temporary)`
  Caught-by: packages/lagrange_engine/test/lagrange/engine/run_trace_task_test.exs:58 -- "a parked run's due job stays available and the run parked"
- [x] 2.3 Add `Lagrange.Engine.Timeline.Source` and port the engine half of `axonn.run.timeline.ex` to `lagrange.engine.run.timeline`; test in `packages/lagrange_engine/test/lagrange/engine/run_timeline_task_test.exs` with `# protects: engine/FR-599`; verify `engine/FR-599/S1` and `S2`. Planned fault: drop a source span that starts after the last engine row; S1 must fail.
  Fault-injection: packages/lagrange_engine/lib/mix/tasks/lagrange.engine.run.timeline.ex -- source spans starting after the last engine row rejected before the sort
  Caught-by: packages/lagrange_engine/test/lagrange/engine/run_timeline_task_test.exs:51 -- "a configured source's span inside the second attempt is a third row after its start"

## 3. Gates

- [x] 3.1 Run `openspec validate ship-the-test-kit-lints-and-run-traces-with-the-engine --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `mix precommit`; verify all pass, and that the new tasks hold no `axonn` word.
  {no-behavior: runs the gates; the new tasks and their docs hold no product name}
