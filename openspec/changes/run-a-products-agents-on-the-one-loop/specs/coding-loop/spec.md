## ADDED Requirements

### Requirement: `coding-loop/FR-291` - a loop agent cannot pass a gate by removing it

A loop session SHALL refuse a Bash command that drops or resets a database, issues `DROP` or `TRUNCATE` through `psql`, runs `mix ash.codegen`, `mix gatehouse.openspec.ash_sync` or a product alias of it without `--check`, deletes a test file, skips git hooks, force-pushes, hard-resets, or archives a change. The refusal SHALL name the rule. A product SHALL be able to add patterns through its `loop:` config. A session outside the loop SHALL NOT get this guard.

#### Scenario: a loop agent drops the database {#coding-loop/FR-291/S1}
- **GIVEN** a loop session's settings layer
- **WHEN** the agent runs `mix ecto.drop`
- **THEN** the command is refused naming the rule, and the same command in a session without the layer is not refused

#### Scenario: a product's own pattern {#coding-loop/FR-291/S2}
- **GIVEN** a product whose `loop: [guard: [deny:]]` holds a pattern for `mix axonn.reset`
- **WHEN** a loop agent runs that command
- **THEN** it is refused naming the product's pattern
