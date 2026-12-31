## ADDED Requirements

### Requirement: `testing/FR-12289` - a product may fail on its quarantine ceiling

`tests: [quarantine_ceiling:]` SHALL say what a count of quarantined tests over a suite's `quarantine` row, a missing row reading 0, does to the `quarantine` step: `:report`, the default, reports it as `testing/FR-059` says, and `:fail` fails the step and names the suite, both numbers and the tests. Any other value SHALL be refused. The setting SHALL change no test's key.

#### Scenario: a ceiling that fails {#testing/FR-12289/S1}
- **GIVEN** `quarantine_ceiling: :fail` and the row `quarantine 0`
- **WHEN** one test is quarantined with an owner and today's date
- **THEN** the step fails and names the test and both numbers

#### Scenario: the default {#testing/FR-12289/S2}
- **GIVEN** the same suite without the setting
- **WHEN** the step runs
- **THEN** the count is reported and nothing fails

#### Scenario: the setting itself {#testing/FR-12289/S3}
- **WHEN** the setting holds another value, or changes between its two
- **THEN** the other value is refused, and no test's key changes
