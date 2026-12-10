## ADDED Requirements

### Requirement: `testing/FR-2082` - a product's slow lane runs in a prepush only on touch, and always in the nightly

A lane of a product's lane table that `Gatehouse.Tests.Lanes` runs MAY declare `deferred: [touch: [glob]]`. In a run
that has a base (`Gatehouse.Base`), the lane SHALL start only when the diff from the base to the tree touches a file
that one of its globs matches or that the closure of one of its test files reaches (`testing/FR-1066`); otherwise it
SHALL start nothing and print `lane LANE deferred: no file of its touch set changed, the nightly runs it`, and the
run's verdict note SHALL name the deferred lanes. A run with no base, the nightly proof of main among them
(`deployment/FR-423`), and a run with `GATEHOUSE_DEFERRED=run` SHALL start every lane. A deferred lane's red in the
nightly SHALL be a base finding for a later branch whose diff leaves its closure alone (`testing/FR-1496`). A
`deferred:` entry whose `touch:` is empty or not a list of strings SHALL be refused at the lane table's load, naming the
lane.

#### Scenario: an untouched slow lane is not started {#testing/FR-2082/S1}
- **GIVEN** a fixture lane table with lanes `test` and `browser`, `browser` declaring `deferred: [touch: ["assets/**", "lib/**/live/**"]]`, and a branch whose diff from its base touches `lib/shop/order.ex` only, outside the closure of the browser tests
- **WHEN** the lanes of the run are started
- **THEN** `test` runs, `browser` starts no `mix test`, the log holds the deferred line for `browser` and the verdict note names `browser`

#### Scenario: a touched slow lane runs {#testing/FR-2082/S2}
- **GIVEN** the lane table of S1 and a branch whose diff touches `assets/js/app.js`
- **WHEN** the lanes of the run are started
- **THEN** `browser` runs with `test`

#### Scenario: a run without a base runs every lane {#testing/FR-2082/S3}
- **GIVEN** the lane table of S1 and a run of main with no base
- **WHEN** the lanes of the run are started
- **THEN** both lanes run and no deferred line is printed

#### Scenario: a malformed deferral is refused {#testing/FR-2082/S4}
- **GIVEN** a lane declaring `deferred: [touch: []]`
- **WHEN** the lane table is loaded
- **THEN** the load fails naming the lane
