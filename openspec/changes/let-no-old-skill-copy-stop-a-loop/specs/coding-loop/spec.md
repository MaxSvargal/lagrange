## ADDED Requirements

### Requirement: `coding-loop/FR-12440` - an old copy of a platform skill warns and refuses no run

The start check of the loop SHALL report a directory under `.claude/skills/` that differs from the pinned platform's skill of that name as a warning naming the skill, the command that refreshes it and the command that removes it, and SHALL NOT refuse a run for it. It SHALL refuse a run when no source provides `lagrange-lane-protocol` (`coding-loop/FR-144`).

#### Scenario: an old copy starts the run with a warning {#coding-loop/FR-12440/S1}
- **GIVEN** a product with a committed `lagrange-lane-protocol` that differs from the pinned copy
- **WHEN** the loop checks a start
- **THEN** the `protocol` check is a warning naming the skill and both commands, and the start has no reason to refuse
