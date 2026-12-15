## ADDED Requirements

### Requirement: `spec-process/FR-006` - the no-behavior marker in Russian

Every reader of a task's no-behavior marker (the task commit, the task
ledger, the lane report, the tier rules and the debt origins) SHALL accept
`{no-behavior: REASON}`, `{no behavior: REASON}` and `{\u043d\u0435\u0442 \u043f\u043e\u0432\u0435\u0434\u0435\u043d\u0438\u044f: REASON}`
alike. Unicode escapes in this document denote the actual Cyrillic characters.
A marker inside backticks is quoted, not set.

#### Scenario: a tick marked in Russian {#spec-process/FR-006/S1}
- **GIVEN** a staged `tasks.md` that ticks a task whose note line is `{\u043d\u0435\u0442 \u043f\u043e\u0432\u0435\u0434\u0435\u043d\u0438\u044f: \u0442\u043e\u043b\u044c\u043a\u043e \u0434\u043e\u043a\u0443\u043c\u0435\u043d\u0442\u0430\u0446\u0438\u044f}` and that has no `Fault-injection:` or `Caught-by:` line
- **WHEN** `mix gatehouse.openspec.task_commit CHANGE --ticked` runs
- **THEN** the commit is made, as it is for `{no-behavior: docs only}`
