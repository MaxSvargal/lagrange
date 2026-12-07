## ADDED Requirements

### Requirement: `billing/FR-2223` — product-selected listed currency for subscription checkout

A trusted product caller SHALL be able to request a new subscription
checkout in a plan's listed currency. The billing layer SHALL resolve
the amount from the plan, reject an unpriced currency before opening a
hosted checkout, and preserve the release currency for callers that
omit the option.

#### Scenario: a configured provider takes the listed currency {#billing/FR-2223/S1}

- **WHEN** a trusted caller requests a listed plan currency the selected provider takes
- **THEN** the checkout uses that currency and the plan's exact listed amount
- **AND** settlement and renewal keep that listed currency for the resulting subscription

#### Scenario: an existing checkout caller omits the currency {#billing/FR-2223/S2}

- **WHEN** an existing caller requests a plan checkout without a currency
- **THEN** the release currency and the current provider conversion rules still apply
