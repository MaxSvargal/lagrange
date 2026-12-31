## ADDED Requirements

### Requirement: `testing/FR-12288` - an unlinked scenario names the interpolated tag that hides its test

When a scenario has no test keyed by it (`testing/FR-016`) and a test carries an interpolated tag whose literal
beginning is the beginning of the scenario's id, the finding SHALL also name that tag, its file and its line, and SHALL
say to write the full id as a literal. Of several such tags it SHALL name the one with the longest beginning. The tag
SHALL link no scenario.

#### Scenario: a tag built in a loop {#testing/FR-12288/S1}
- **GIVEN** a requirement with two scenarios, a test tagged in a `for` with the requirement's id and an interpolated scenario, and one whose tag is interpolated earlier
- **WHEN** the link check runs
- **THEN** both scenarios are findings, and each names the tag with the longest beginning, its file and line and the fix
