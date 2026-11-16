## ADDED Requirements

### Requirement: `deployment/FR-385` - the prepush helper names the checkout a run used

`lagrange-prepush --checkout SHORTSHA` SHALL print the seat clone of the run of that sha, read from the seat it recorded at start, and SHALL exit 2 naming the sha when no run of it recorded a seat. `lagrange-prepush --wait SHORTSHA` SHALL print `checkout: <seat clone>` as its last line before it exits with the run's code.

#### Scenario: a run on seat 2 {#deployment/FR-385/S1}
- **GIVEN** `PREPUSH_SEATS=2`, `PREPUSH_CLONE=<home>/prepush/demo` and a run of `deadbeef` that recorded seat 2 and wrote exit code 0
- **WHEN** `lagrange-prepush --checkout deadbeef` and `lagrange-prepush --wait deadbeef` run
- **THEN** the first prints `<home>/prepush/demo-2` and exits 0, and the second ends with the line `checkout: <home>/prepush/demo-2` and exits 0; a run that recorded seat 1 prints `<home>/prepush/demo`

#### Scenario: no run of the sha {#deployment/FR-385/S2}
- **GIVEN** no seat recorded for `cafebabe`
- **WHEN** `lagrange-prepush --checkout cafebabe` runs
- **THEN** it exits 2 and its error names `cafebabe`
