# Tasks

The code is on the branch that carries this draft. The tasks are ticked once a person approves the change.

## 1. Shorter sessions

- [x] 1.1 Hand over at the soft share of 0.55 and rotate against it in `packages/lagrange_loop/lib/lagrange/loop/batch.ex` (`coding-loop/FR-052/S1`, `coding-loop/FR-052/S3`), checked in `packages/lagrange_loop/test/lagrange/loop/session_budget_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/config.ex:165 -- set the soft share to 0.75
  Caught-by: packages/lagrange_loop/test/lagrange/loop/session_budget_test.exs:45 -- S3 failed
  Notes: landed before this record; the faults were injected again on 2026-12-30.

## 2. Smaller code

- [x] 2.1 Add `packages/gatehouse/lib/gatehouse/source_rules/families.ex` (`testing/FR-12197/S1`, `testing/FR-12197/S2`, `testing/FR-12197/S3`), checked in `packages/gatehouse/test/gatehouse/source_rules/families_test.exs`.
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules/families.ex:61 -- reported a module the base holds; passed a blank reason; passed a raised ceiling
  Caught-by: packages/gatehouse/test/gatehouse/source_rules/families_test.exs:39 -- S1, S2 and S3 failed, one per fault
  Notes: landed before this record; the faults were injected again on 2026-12-30.
- [x] 2.2 Report the lines per ticked task in `packages/gatehouse/lib/gatehouse/lines_per_task.ex` (`testing/FR-12198/S1`), checked in `packages/gatehouse/test/gatehouse/lines_per_task_test.exs`.
  Fault-injection: packages/gatehouse/lib/gatehouse/lines_per_task.ex:50 -- added the removed lines to the net count
  Caught-by: packages/gatehouse/test/gatehouse/lines_per_task_test.exs:7 -- S1 failed
  Notes: landed before this record; the faults were injected again on 2026-12-30.
- [x] 2.3 Warn of a long module description in `ops/lib/gates/source_rules/comment_budget.ex` (`testing/FR-12199/S1`), checked in `ops/test/gates/comment_budget_test.exs`.
  Fault-injection: ops/lib/gates/source_rules/comment_budget.ex:15 -- raised the budget to 800 lines
  Caught-by: ops/test/gates/comment_budget_test.exs:86 -- S1 failed
  Notes: landed before this record; the faults were injected again on 2026-12-30.
