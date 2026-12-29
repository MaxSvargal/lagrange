## ADDED Requirements

### Requirement: `coding-loop/FR-602` - a host prepush row with status green stages main

The staging of `coding-loop/FR-361` SHALL take a `prepush` row of the host's
verdict stream as passed when its status is `green` or `ok`, and SHALL treat
any other status as not passed. Every reader in `lagrange_loop` that decides
whether a verdict row passed SHALL decide it by the one predicate
`Lagrange.Loop.Verdicts.passed?/1`.

#### Scenario: a row as the host writes it deploys {#coding-loop/FR-602/S1}
- **GIVEN** a product with `staging: [deploy: ARGV]` and no hold, and a verdict row `{"row":"verdict","gate":"prepush","status":"green","exit":0}` for main at C, as `lagrange-verdict end prepush C RUN 0` writes it
- **WHEN** `Lagrange.Loop.Staging.from_verdict/3` reads that row
- **THEN** the deploy runs once for C and a `serve` verdict row names C

#### Scenario: a red or cancelled row waits {#coding-loop/FR-602/S2}
- **GIVEN** the same product and a host verdict row for main at C with status `red`, and another with status `cancelled`
- **WHEN** `from_verdict/3` reads each row
- **THEN** no deploy runs and the result is `{:waiting, _}`
