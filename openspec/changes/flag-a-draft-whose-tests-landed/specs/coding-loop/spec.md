## ADDED Requirements

### Requirement: `coding-loop/FR-2044` - the health pass names a draft whose tests landed

The health pass SHALL open one alert item `landed-draft:REPO:CHANGE` for each open change with `status: draft` in the checked-out base of repository `REPO` that has at least one scenario id cited by a `@tag scenario:` test of that base. The item SHALL name the cited and total scenario counts and the citing test files, and its act SHALL name the reconcile order: approve, then tick the tasks whose cited tests are green, or drop the draft. The item SHALL be opened once, kept while the change stays a draft and resolved by the first health pass after the change is approved, archived or deleted.

#### Scenario: a draft with cited scenarios opens one item {#coding-loop/FR-2044/S1}
- **GIVEN** a base whose open draft `c` has scenarios `S1` and `S2`, and a test on the base tagged `scenario: "<cap>/FR-N/S1"` for `c`'s `S1`
- **WHEN** the health pass runs twice
- **THEN** one item `landed-draft:REPO:c` is open, naming 1 of 2 scenarios cited and the test's file

#### Scenario: a draft with no cited scenario opens nothing {#coding-loop/FR-2044/S2}
- **GIVEN** a base whose open draft `d` has scenarios no test on the base cites
- **WHEN** the health pass runs
- **THEN** no `landed-draft` item names `d`

#### Scenario: approving the change resolves its item {#coding-loop/FR-2044/S3}
- **GIVEN** the open item `landed-draft:REPO:c` of S1
- **WHEN** `c` is approved on the base and the health pass runs
- **THEN** the item is resolved
