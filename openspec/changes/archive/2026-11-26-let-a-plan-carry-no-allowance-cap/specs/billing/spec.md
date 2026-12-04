## MODIFIED Requirements

### Requirement: `billing/FR-008` — the price list is the product's named plans, each with prices, an allowance and features

A product SHALL sell the plans it seeds, named in one place and in its
order. Every list of plans the platform shows or validates for that
product SHALL be that list. The app builder seeds Free, Pro, Business and
Enterprise, in that order.

Seeding the price list SHALL write each plan with:

- its price in each currency it is sold in;
- its allowance;
- its features.

A plan sold by contact SHALL carry no list price. The allowance SHALL be
stated in credits, and a credit SHALL be a fixed number of metered tokens,
so the allowance a person reads and the tokens the meter counts are the
same quantity. Provider references SHALL be left for the operator to fill,
and a value the operator filled SHALL survive a later seed that leaves it
empty.

A plan sold by contract MAY carry no allowance: it then has no included
credits and no hard limit (`metering/FR-036`), and its usage is billed by its
contract after the period.

#### Scenario: seeding twice leaves the four plans once {#billing/FR-008/S1}

- **WHEN** the builder's price list is seeded twice
- **THEN** there is one row for each of Free, Pro, Business and Enterprise
- **AND** each carries the seed file's prices, allowance and features

#### Scenario: Enterprise has no list price {#billing/FR-008/S2}

- **WHEN** the builder's price list is seeded
- **THEN** Free costs nothing, Pro and Business carry a monthly price
- **AND** Enterprise carries none

#### Scenario: a plan with no allowance has no hard limit {#billing/FR-008/S3}

- **WHEN** a tenant on a plan seeded with no allowance has used any number of credits this period
- **THEN** it is not at its hard limit
