## ADDED Requirements

### Requirement: `gates/FR-026` - the prepush reads the worktree's build first

The prepush step list SHALL begin with a step `worktree_check` that runs `Gatehouse.OpenSpec.Warm.check/1` on the checkout, starts no `mix`, reads no file content, and fails naming each dependency and its fix before any step that compiles starts. The step SHALL fail itself when it takes longer than 1 second.

#### Scenario: the step is first {#gates/FR-026/S1}
- **GIVEN** the prepush step list
- **WHEN** it is read
- **THEN** its first step is `worktree_check` and it is in class `reads`

#### Scenario: a dangling link ends the run before a compile {#gates/FR-026/S2}
- **GIVEN** a tree whose `_build/test/lib/picosat_elixir/priv` link dangles
- **WHEN** the prepush runs
- **THEN** `worktree_check` is red naming `picosat_elixir` and no step that compiles has started

#### Scenario: a slow check fails itself {#gates/FR-026/S3}
- **GIVEN** a check that takes longer than 1 second
- **WHEN** the step runs
- **THEN** it is red naming the budget and the time taken
