## 1. The blocked note

- [x] 1.1 Write `coding-loop/FR-234/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/soft_limit_test.exs`; red on `main`. Then add `blocked` to the note schema and system text in `Prompt`, and the blocked branch, the `tasks.md` filter and the current-line insert in `Runner` by design D1 to D3. Verify S1 to S3 and the rest of the file. Oracle: dropping the blocked branch gives the split ask; dropping the filter commits the `tasks.md` subtask; inserting at the old line puts the subtask inside task 1.1.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- changed `blocked = blocked(note)` to `blocked = nil` in overflowed/7
  Caught-by: packages/lagrange_loop/test/lagrange/loop/soft_limit_test.exs -- "coding-loop/FR-234/S1 a blocked note parks the task with its blocker and adds no stable part"
- [x] 1.2 Verify the progress filter and the line fix by breaking each. Oracle: `&(&1 == progress)` made `&(&1 == nil)` fails S2; `(at || task.line - 1) + 1` made `task.line` fails S3.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- changed `task.line` use in add_subtask/4 back to the recorded line
  Caught-by: packages/lagrange_loop/test/lagrange/loop/soft_limit_test.exs -- "coding-loop/FR-234/S3 a stable-part subtask lands under its own task after earlier tasks grew tasks.md"

## 2. Stored atoms

- [x] 2.1 Write `coding-loop/FR-234/S4` and `S5` first in `packages/lagrange_loop/test/lagrange/loop/store_read_test.exs`, plus the engine check in `packages/lagrange_engine/test/lagrange/engine/atom_attributes_closed_test.exs`. Then constrain `TaskRun.radius`, `Loop.outcome`, `Experiment.stop_code` and `HostConsumption.unit` by design D4. Verify both files and `mix ash.codegen --check`. Oracle: an unconstrained atom attribute fails the closed-set check.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/store/task_run.ex -- changed radius `constraints: [one_of: [:contained, :coupled, :critical]]` to `constraints: []`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/store_read_test.exs -- "coding-loop/FR-234/S4 every atom the store keeps names its closed set, so a fresh VM can load it"

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate park-a-blocked-task-with-its-blocker --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
