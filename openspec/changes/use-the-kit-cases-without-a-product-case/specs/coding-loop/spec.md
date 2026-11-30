## ADDED Requirements

### Requirement: `coding-loop/FR-1966` - a task marked mechanical runs on the mechanical model

A task line of `tasks.md` that carries `{tier: mechanical}` SHALL launch on the model of `loop: [models: [mechanical:]]`, which SHALL default to `"sonnet"`, whatever the account window holds. When its check has failed twice, its next turn SHALL launch on the coder model. The launch record SHALL name the model of each turn. A task without the marker SHALL launch as before, and `coding-loop/FR-1877` SHALL still apply to it.

#### Scenario: a marked task on sonnet {#coding-loop/FR-1966/S1}
- **GIVEN** a change with task 1.1 marked `{tier: mechanical}` and task 1.2 unmarked, and `models: [coder: "opus"]`
- **WHEN** the loop launches both
- **THEN** 1.1's launch record names `sonnet` and 1.2's names `opus`

#### Scenario: two failed checks move it to the coder model {#coding-loop/FR-1966/S2}
- **GIVEN** task 1.1 of S1 whose check fails twice
- **WHEN** the loop launches its third turn
- **THEN** the turn runs on `opus` and the record names both models
