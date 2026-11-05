## ADDED Requirements

### Requirement: `platform/FR-212` - an upgrade notice says how many calls its line holds

An upgrade notice that names a call site SHALL say how many matching calls the line holds when it holds more than one.

#### Scenario: two calls on one line {#platform/FR-212/S1}
- **GIVEN** a product file with two calls of the retargeted function on one line
- **WHEN** the upgrade runs
- **THEN** one notice names that line and says it holds 2 calls
