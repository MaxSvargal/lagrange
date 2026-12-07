Recommended: none
Blast-radius: critical
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# The owner answers `scr/001-webhooks-fr-004-s3-has-no-subject.md`, `scr/002-billing-fr-016-s3-has-no-provider-cancel.md` and `scr/003-billing-fr-009-s2-is-a-product-screen.md`, each by writing its decision and date in the SCR; the spec and contract edits each answer names follow as their own task. Verify: each answered scenario's row leaves `ops/baselines/unlinked_scenarios.baseline` and `mix openspec.check` passes; oracle: dropping a scenario's row without linking or moving the scenario fails `mix openspec.check` with an unlinked finding.

Task 5.1 of tasks.md.

## Decision

Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: nothing left to answer; the owner decided SCR-001, SCR-002 and SCR-003 on 2026-11-05, each SCR holds its decision, and tasks 6.1 to 6.5 carry the edits. Reason: the queue item outlived its answer.

Done: 2026-12-03 orchestrator
