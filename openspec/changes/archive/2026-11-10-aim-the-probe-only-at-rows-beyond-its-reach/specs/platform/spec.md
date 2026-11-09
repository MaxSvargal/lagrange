## ADDED Requirements

### Requirement: `platform/FR-234` - the probe's row for another owner carries nothing of the probe's own

When the probe makes a row of another visitor, account or organization
to aim an update or delete at, that row SHALL carry none of the probe's
own ownership values: not its `visitor_id`, `user_id`,
`organization_id`, nor a `sample_of` naming one of its rows. An
operation that refuses another owner's row SHALL produce no finding for
that check.

#### Scenario: a visitor row that follows the account {#platform/FR-234/S1}
- **GIVEN** an application with accounts and a visitor-scoped resource whose rows follow the account, with one row of the probe's signed-in visitor
- **WHEN** the probe makes another visitor's row of it
- **THEN** the row's `visitor_id` and `user_id` differ from the probe's, and its `sample_of` is empty

#### Scenario: a correct update is not a finding {#platform/FR-234/S2}
- **GIVEN** the resource of S1 and an update operation whose policy admits only the row's own visitor or account
- **WHEN** the probe reports that operation
- **THEN** no finding names another visitor or another account

#### Scenario: a real leak is still found {#platform/FR-234/S3}
- **GIVEN** the resource of S1 and an update operation with no ownership check
- **WHEN** the probe reports that operation
- **THEN** one finding names another visitor's row as changed

### Requirement: `platform/FR-235` - a signed-in probe has a visitor row of its own to change

When the probe signs in to an application with accounts and a
visitor-scoped resource has no row of the probe's visitor, the probe
SHALL make one before it looks for that resource's update or delete
form.

#### Scenario: an empty visitor resource with accounts {#platform/FR-235/S1}
- **GIVEN** an application with accounts and a visitor-scoped resource with no rows
- **WHEN** the probe reports its update operation
- **THEN** the report shows the update submitted on the probe's own row, and no finding says the form was not found

### Requirement: `platform/FR-236` - a relation is aimed only at a row its owner may not read

When the probe fills a form's relation control with another owner's row
and expects a refusal, it SHALL use only a row the probe's signed-in
owner may not read. A related row the owner may read SHALL NOT be
reported as a cross-owner write. When every other owner's row is
readable, the probe SHALL report the relation as not probed, with that
reason.

#### Scenario: an order on another seller's public item {#platform/FR-236/S1}
- **GIVEN** an order form with an item control, and items anyone may read, one of them another account's
- **WHEN** the probe reports the order operation
- **THEN** no finding names the other account's item, and the report says the item relation was not probed because every other owner's row is readable

#### Scenario: a private item is still tried {#platform/FR-236/S2}
- **GIVEN** the order form of S1, and items only their own account may read
- **WHEN** the probe reports the order operation
- **THEN** the probe submits the order with another account's item and expects a refusal
