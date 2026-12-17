# Tasks

The owner approved this contract on 2026-12-17.

## 1. Separate advice from refusal

- [x] 1.1 Check verification/FR-9169/S1 and verification/FR-9169/S2 in the existing skill budget suite. Verify an overrun alone passes and a missing router entry still blocks.
  Fault-injection: packages/gatehouse/lib/gatehouse/skill_budget.ex -- the original description finding blocked without a routing defect
  Caught-by: packages/gatehouse/test/gatehouse/skill_budget_test.exs -- model-invoked descriptions past the ceiling are named
- [x] 1.2 Report comment overruns from both the source rule and the command. Verify a touched overrun retains its file and line in the existing ops test.
  Fault-injection: ops/lib/gates/source_rules/comment_budget.ex -- the original finding lacked the report flag and the command raised
  Caught-by: ops/test/gates/comment_budget_test.exs -- a diff over the budget gets one finding per block, at the block's first line
- [x] 1.3 Prepare the workspace docs setting for an owner. Verify on a copy that the same overrun warns with the setting removed and fails when explicitly hot. {no-behavior: proposed configuration}

## 2. Make the existing space useful

- [x] 2.1 Check verification/FR-9169/S3 in the prompt budget suite and exercise module selection in the pack suite. Compare distinct defects, repeated positions and a function after six other modules.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- the original ordering hid the next cause behind twenty copies at different locations
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prompt_budget_test.exs -- repeated locations leave room for another cause and a fix

## Workspace setting

The owner approved the workspace change on 2026-12-17. The test copy accepted 4750 bytes in both modes and reported 4751 bytes in advisory mode. Explicit hot rows remain available to consumers.

Approval estimates by task: 1.1 (deep), 1.2 (deep), 1.3 (mechanical), 2.1 (deep).
