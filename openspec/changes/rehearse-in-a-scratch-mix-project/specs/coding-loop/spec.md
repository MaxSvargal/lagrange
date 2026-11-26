## ADDED Requirements

### Requirement: `coding-loop/FR-869` - the commands the coder's prompt orders run in the rehearsal's scratch repository

The scratch repository of `mix lagrange.loop rehearse` SHALL be a Mix project with no dependencies in which every `mix` command the coder's system prompt orders exits 0, and in which a build directory Mix writes is ignored by git.

#### Scenario: the ordered commands run {#coding-loop/FR-869/S1}
- **GIVEN** a rehearsal whose coder writes an unformatted `lib/a.ex`
- **WHEN** it runs each `mix` command the coder's system prompt orders, in the checkout it was started in
- **THEN** each exits 0, `lib/a.ex` is formatted, and the rehearsal converges

#### Scenario: a build stays out of the diff {#coding-loop/FR-869/S2}
- **GIVEN** a rehearsal whose coder writes `lib/a.ex`
- **WHEN** it runs `mix compile` in the checkout it was started in
- **THEN** it exits 0 and `lib/a.ex` is the only changed path git reports
