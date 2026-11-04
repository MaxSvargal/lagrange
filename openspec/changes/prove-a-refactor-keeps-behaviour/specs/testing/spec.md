## ADDED Requirements

### Requirement: `testing/FR-1004` — a refactor is compared with the base on the suite's recorded calls

`mix gatehouse.behaviour record --modules M... --base REF --out FILE`
SHALL run the test suite twice on a checkout of the base with the
public functions of the named modules traced, and write each call's
module, function, arguments and result or raised error, up to
`max_calls` per function. It SHALL drop a call whose arguments or result
hold a pid, reference, function or port, a call during which the
product's repo ran a query, and a call whose two recorded results
differ. `mix gatehouse.behaviour compare FILE` SHALL replay each kept
call on the working tree's build, fail naming each function whose
result differs with its arguments and both results, and print the
counts of calls kept and dropped by reason.

#### Scenario: a refactor that keeps results {#testing/FR-1004/S1}
- **GIVEN** a recording of `App.Price.total/2` and a diff that rewrites its body with the same results
- **WHEN** `compare` runs
- **THEN** it passes and prints the calls kept

#### Scenario: a changed result {#testing/FR-1004/S2}
- **GIVEN** a diff that changes the rounding in `App.Price.total/2`
- **WHEN** `compare` runs
- **THEN** it fails naming the function, one call's arguments, and the base and new results

#### Scenario: a clock {#testing/FR-1004/S3}
- **GIVEN** a function whose result holds the current time
- **WHEN** `record` runs
- **THEN** its calls are dropped as non-deterministic, and `compare` counts them under that reason

#### Scenario: a query {#testing/FR-1004/S4}
- **WHEN** a traced call runs a repo query
- **THEN** it is dropped as data-dependent, and the counts say so
