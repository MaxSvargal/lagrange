## ADDED Requirements

### Requirement: `testing/FR-1637` - every name a surface row replaces is a hygiene rule

The `package_surface` step SHALL fail on a name in a surface row's
`replaces:` that is not the name of a rule of the configured hygiene rule
set, naming the entry and the name.

#### Scenario: a replaced name that is no rule fails {#testing/FR-1637/S1}
- **GIVEN** a rule set with the rule `sleep`, and a surface row whose `replaces:` holds `:sleep` and `:naps`
- **WHEN** the `package_surface` step runs
- **THEN** it fails naming the row's entry and `naps`, and passes once `:naps` is removed
