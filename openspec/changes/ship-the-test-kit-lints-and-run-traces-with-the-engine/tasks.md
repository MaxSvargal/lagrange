## 1. Lints

- [ ] 1.1 Port `lint.examples.ex`, `lint.tautology.ex` and `lint.max_runs.ex` from axonn's `apps/axonn/dev/test_kit/mix_tasks/` to `lagrange.engine.lint.*` in `packages/lagrange_engine/lib/mix/tasks/`, with project-derived paths and the `--ceiling` flag; port the message cases of axonn's `test/mix_tasks/gate_fixes_test.exs` and add a fixture umbrella in `packages/lagrange_engine/test/lagrange/test_kit/lints_test.exs`, opening with `# protects: verification/FR-1075, verification/FR-019`; verify `verification/FR-1075/S3` and `verification/FR-019/S1`. Planned fault: keep the `apps/*/test` glob inline; S3's fixture under another root must fail.
- [ ] 1.2 Drop the `dead` marks on `Lagrange.Examples.Lint` from `packages/lagrange_engine/surface.baseline`; verify `mix gatehouse.surface`.
- [ ] 1.3 Port `lint.untested_actions.ex` to `lagrange_test_kit.untested_actions` with the project's apps and domains in place of `:axonn` and `apps/`; port axonn's `test/promoted/test_the_product_through_the_kit/untested_actions_test.exs` to `packages/lagrange_test_kit/test/lagrange_test_kit/untested_actions_test.exs` with `# protects: testing/FR-077, verification/FR-1075`; verify `verification/FR-1075/S1` and `S2` and `testing/FR-077/S1` and `S2`. Planned fault: count read actions; `testing/FR-077/S2` must fail.
- [ ] 1.4 Point `docs/agents/testing-pipelines.md` at the package tasks in place of "axonn's gates"; verify `mix gatehouse.doc_rules`.

## 2. Engine tasks

- [ ] 2.1 Port `engine.test.coverage.ex` to `lagrange.engine.test.coverage`, setting `LAGRANGE_ENGINE_TEST_COVERAGE`; test in `packages/lagrange_engine/test/lagrange/test_kit/coverage_task_test.exs` with `# protects: engine/FR-597`; verify `engine/FR-597/S1`. Planned fault: set `AXONN_ENGINE_TEST_COVERAGE` as axonn's copy does; S1 must fail.
- [ ] 2.2 Port `axonn.run.trace.ex` to `lagrange.engine.run.trace` over the run resource's repo; port axonn's `test/mix_tasks/axonn_run_trace_test.exs` to `packages/lagrange_engine/test/lagrange/engine/run_trace_task_test.exs` with `# protects: engine/FR-598`; verify `engine/FR-598/S1` and `S2`. Planned fault: start the engine application in place of the repo; S2 must fail.
- [ ] 2.3 Add `Lagrange.Engine.Timeline.Source` and port the engine half of `axonn.run.timeline.ex` to `lagrange.engine.run.timeline`; test in `packages/lagrange_engine/test/lagrange/engine/run_timeline_task_test.exs` with `# protects: engine/FR-599`; verify `engine/FR-599/S1` and `S2`. Planned fault: drop a source span that starts after the last engine row; S1 must fail.

## 3. Gates

- [ ] 3.1 Run `openspec validate ship-the-test-kit-lints-and-run-traces-with-the-engine --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `mix precommit`; verify all pass, and that the new tasks hold no `axonn` word.
