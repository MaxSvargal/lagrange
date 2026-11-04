## ADDED Requirements

### Requirement: `testing/FR-1014` — the rows of an explained value add up to it

For each aggregate or calculation declaring `explain`, a suite that uses
the explain kit on its resource SHALL derive a test that writes generated
source rows, reads the value and its explanation as an actor who may read
every row, and asserts that the fold of the returned rows equals the
value. For a calculation the fold SHALL be the function the calculation
declares alongside its source query. Changing an aggregate's filter
without changing its source query SHALL fail the test.

#### Scenario: a filter that drifts from its rows is caught {#testing/FR-1014/S1}
- **GIVEN** a calculation whose value sums only posted rows and whose source query returns every row
- **WHEN** the derived test runs over generated rows that include unposted ones
- **THEN** it fails naming the calculation and the difference
