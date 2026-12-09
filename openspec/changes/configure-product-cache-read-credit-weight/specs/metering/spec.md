## MODIFIED Requirements

### Requirement: `metering/FR-002` — a usage figure states what it counts, and does not state a price

Consumption shown to a builder SHALL name the unit it is counted in and the
period it covers. It SHALL be shown in credits against the plan's included
credits for the period, split into one line for agents and one line for image
generation, with the number of images generated beside the image line. It
MUST NOT be presented as an amount of money: no currency figure appears on it.

The credits shown are the same credits the plan's allowance and overage are
counted in (`billing/FR-004`, `billing/FR-010`), so the region and the invoice
cannot disagree about what was used.

Records for which consumption was funded by a tenant-supplied credential and
records funded by the platform are different facts about who paid; where both
are shown, they MUST be distinguishable, and consumption funded by the tenant's
own credential MUST NOT be shown as drawing on the plan's credits.

A product MAY set the weight of platform-funded cache-read tokens relative to
ordinary input. The default SHALL be full weight. Credit usage for the open
period and its allowance, hard limit and applicable overage SHALL apply the
same weight before rounding. Raw usage, provider costs, and settled charges
SHALL retain their recorded values.

#### Scenario: usage is shown {#metering/FR-002/S1}
- **WHEN** a builder opens the usage region
- **THEN** each figure names its unit and the period it covers
- **AND** the region shows credits used of the plan's included credits, with
  an Agents line and an Images line
- **AND** nothing on the region states an amount of money

#### Scenario: who paid is not collapsed {#metering/FR-002/S2}
- **WHEN** consumption funded by the organization's own credential and
  consumption funded by the platform both exist in the period
- **THEN** the region distinguishes them

#### Scenario: cache reads are counted at the product's rate {#metering/FR-002/S3}
- **GIVEN** a product weights platform-funded cache reads at one tenth
- **AND** a tenant's 125-credit allowance uses 50,000 weighted tokens per credit
- **WHEN** the open period has 17,152,854 cache-read tokens and 922,928 other ordinary agent tokens
- **THEN** its unrounded usage is 52.764268 credits
- **AND** displayed usage and hard-limit standing use the same weighted usage
- **AND** the tenant is below its hard limit

#### Scenario: the full rate is the default {#metering/FR-002/S4}
- **GIVEN** a product that has selected no cache-read weight
- **WHEN** a tenant consumes platform-funded cache-read tokens
- **THEN** each cache-read token counts the same as an ordinary input token
