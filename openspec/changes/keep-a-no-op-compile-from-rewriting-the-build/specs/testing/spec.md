## ADDED Requirements

### Requirement: `testing/FR-1053` - a no-op compile rewrites no build file

A `mix compile` at the repository root with no source, configuration
or dependency changed since the last compile SHALL write no file under
`_build/` and SHALL consolidate no protocol.

#### Scenario: twice in a row {#testing/FR-1053/S1}
- **GIVEN** a workspace compiled once in the test environment
- **WHEN** `MIX_ENV=test mix compile --verbose` runs again
- **THEN** it prints no `Consolidated` line, and no file under `_build/test` has a newer modification time than before the run, except `compile.boundary_view_v2` files whose bytes are unchanged
