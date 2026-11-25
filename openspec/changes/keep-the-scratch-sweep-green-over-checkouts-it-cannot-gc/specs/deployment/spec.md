## ADDED Requirements

### Requirement: `deployment/FR-583` - the daily sweep skips a checkout it cannot gc and does not fail for what gc keeps

The daily scratch sweep SHALL run `mix lagrange.loop gc` only in a checkout under the account's `loops` directory that holds a `mix.exs`, SHALL write one notice-level journal line naming each checkout it skipped, and SHALL exit 0 when the only things it did not remove are skipped checkouts and the parked, interrupted and unclean entries `gc` lists as kept. It SHALL still exit 1 for a path it could not remove and for a `gc` that failed in a Mix project.

#### Scenario: a checkout without a Mix project is skipped {#deployment/FR-583/S1}
- **GIVEN** a loop account whose `loops/demo` holds only `.git` and `mix.lock`
- **WHEN** the sweep runs
- **THEN** it exits 0, `mix` is not started in `loops/demo` and the journal line names `loops/demo` as skipped

#### Scenario: parked runs are reported and the sweep succeeds {#deployment/FR-583/S2}
- **GIVEN** a Mix checkout whose `gc` prints `parked: run` lines and exits 0
- **WHEN** the sweep runs
- **THEN** it exits 0 and the lines are in the output

#### Scenario: a gc that fails in a Mix project still fails the sweep {#deployment/FR-583/S3}
- **GIVEN** a Mix checkout whose `gc` exits 1
- **WHEN** the sweep runs
- **THEN** it exits 1 and names the checkout
