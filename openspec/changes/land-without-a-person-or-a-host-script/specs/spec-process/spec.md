## ADDED Requirements

### Requirement: `spec-process/FR-006` - the no-behavior marker in Russian

Every reader of a task's no-behavior marker (the task commit, the task
ledger, the lane report, the tier rules and the debt origins) SHALL accept
`{no-behavior: REASON}`, `{no behavior: REASON}` and `{нет поведения: REASON}`
alike, as the repository accepts Cyrillic text in tasks. A marker inside
backticks is quoted, not set.

#### Scenario: a tick marked in Russian {#spec-process/FR-006/S1}
- **GIVEN** a staged `tasks.md` that ticks a task whose note line is `{нет поведения: только документация}` and that has no `Fault-injection:` or `Caught-by:` line
- **WHEN** `mix gatehouse.openspec.task_commit CHANGE --ticked` runs
- **THEN** the commit is made, as it is for `{no-behavior: docs only}`
