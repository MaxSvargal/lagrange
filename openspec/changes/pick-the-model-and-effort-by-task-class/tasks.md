## 1. The marker

- [ ] 1.1 Write `coding-loop/FR-164/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/task_class_test.exs` and the check's case in the same file; red on `main`, where the parser drops the marker. Then read `{class:}` in the task parser and add the class check to `mix openspec.check` by design D1. Verify S1 to S3. Oracle: S3 names the scenario id; a check that only validates names passes S3's task and fails it.
  Fault-injection: the scenario-id test is dropped, and then an unmarked task gets class `nil` instead of `default`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/task_class_test.exs`.
- [ ] 1.2 Write `coding-loop/FR-164/S4` first in `packages/lagrange_loop/test/lagrange/loop/planner_class_test.exs`; red until the planner marks. Then mark mechanical tasks by write set in the planner by design D2. Verify S4. Oracle: the test-writing task stays unmarked; a rule keyed on the word "docs" in the task text marks it when its text mentions docs and fails S4.
  Fault-injection: the rule reads the task text instead of its write set.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/planner_class_test.exs`.

## 2. The entry

- [ ] 2.1 Write `coding-loop/FR-165/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/class_models_test.exs`; red on `main`, which has no `classes:` key. Then add `classes:` to the settings schema, resolve the class entry by design D3, split batches by class, and refuse a class on the reviewer's model. Verify S1 to S3 and `coding-loop/FR-022/S3` and `S4`. Oracle: S1 runs two sessions on M1 and M2; a resolver that ignores `radii:` runs S2's task on M1 and fails S2.
  Fault-injection: `radii:` is ignored, and then a batch takes the next task whatever its class.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/class_models_test.exs`.
- [ ] 2.2 Write `coding-loop/FR-165/S4` first in the same file with a scripted model double that fails the check twice; red until escalation exists. Then escalate by design D4 and emit `class_escalated`. Verify S4. Oracle: the third session's model is M2 and the event names both models; escalating after one failure runs the second repair on M2 and fails S4.
  Fault-injection: escalation fires after one failed check, and then the event omits the class.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/class_models_test.exs`.

## 3. The figures

- [ ] 3.1 Write `coding-loop/FR-166/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/status_classes_test.exs` over fixture run logs; red on `main`. Then add per-class figures and the "does not pay" rule to `status` and `status --json`. Verify S1 to S3. Oracle: S3 names no rule with four tasks and S2 names one with five; a threshold of `>= 4` names a rule in S3 and fails it.
  Fault-injection: the minimum is four tasks, and then escalated tasks are left out of the class's cost.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/status_classes_test.exs`.

## 4. Lanes

- [ ] 4.1 Write `coding-loop/FR-167/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_class_test.exs`; red until `lane.start` prints the entry. Then make `lane.start` print one line per class and write `.gatehouse/lane.json`, and `lane.report` read it, by design D5. Verify S1 and S2. Oracle: S2's report names M1 though the settings now say M2; a report that reads the current settings instead of `lane.json` names M2 and fails S2.
  Fault-injection: the report reads the current settings instead of `lane.json`.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_class_test.exs`.
- [ ] 4.2 Write `coding-loop/FR-167/S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_class_test.exs`; red on `main`. Then rewrite the model line of `lagrange-orchestrator/references/lanes.md` to take the model from `lane.start` and start one lane per class. Verify S3 and the `prompt_names` step. Oracle: the test fails on the current text, which names the radius only.
  Fault-injection: the reference keeps "the model the settings pin for the change's blast radius".
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_class_test.exs`.

## 5. Gates

- [ ] 5.1 Confirm `coding-loop/FR-164` to `FR-167` are still this change's (`mix gatehouse.openspec.id_next coding-loop --peek` and the reservation file), renumbering if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate pick-the-model-and-effort-by-task-class --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
