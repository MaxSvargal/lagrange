## ADDED Requirements

### Requirement: `platform/FR-098` — a generator's template is a checked file

A generator's Elixir template SHALL be a file that a parser and the formatter can read. A heredoc holding a module definition SHALL NOT be a template.

#### Scenario: a template in a heredoc {#platform/FR-098/S1}
- **WHEN** a package adds a heredoc that opens `defmodule MyApp`
- **THEN** the gate fails and names the file and line

#### Scenario: a template that doesn't parse {#platform/FR-098/S2}
- **WHEN** a template file has a syntax error
- **THEN** the suite fails and names the file

#### Scenario: output is unchanged {#platform/FR-098/S3}
- **WHEN** a moved generator runs for a named product
- **THEN** its output matches the golden file recorded before the move
