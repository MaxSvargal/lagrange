## ADDED Requirements

### Requirement: `metering/FR-043` — a product can weight cache reads in platform credit usage

A product MAY set the weight of platform-funded cache-read tokens relative to
ordinary input. The default SHALL be full weight. Credit usage for the open
period and its allowance, hard limit and applicable overage SHALL apply the
same weight before rounding. Raw usage, provider costs, and settled charges
SHALL retain their recorded values.

#### Scenario: cache reads are counted at the product's rate {#metering/FR-043/S1}
- **GIVEN** a product weights platform-funded cache reads at one tenth
- **AND** a tenant's 125-credit allowance uses 50,000 weighted tokens per credit
- **WHEN** the open period has 17,152,854 cache-read tokens and 922,928 other ordinary agent tokens
- **THEN** its unrounded usage is 52.764268 credits
- **AND** displayed usage and hard-limit standing use the same weighted usage
- **AND** the tenant is below its hard limit

#### Scenario: the full rate is the default {#metering/FR-043/S2}
- **GIVEN** a product that has selected no cache-read weight
- **WHEN** a tenant consumes platform-funded cache-read tokens
- **THEN** each cache-read token counts the same as an ordinary input token

#### Scenario: billing applies the same weight with mixed usage {#metering/FR-043/S3}
- **GIVEN** a product with a cache-read weight and a tenant with platform-funded tokens, tenant-funded tokens, cache writes, and separately priced image usage
- **WHEN** current-period usage is read for standing and applicable overage
- **THEN** both calculations apply the product weight only to platform-funded cache reads
- **AND** raw token counts, provider cost, and settled charges retain their recorded values
