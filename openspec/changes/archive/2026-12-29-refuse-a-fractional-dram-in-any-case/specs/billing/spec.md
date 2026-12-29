## ADDED Requirements

### Requirement: `billing/FR-1954` - a fractional dram is refused whatever the currency's case

The AmeriaBank provider SHALL refuse an order priced in fractions of a
dram before anything reaches the bank, whether the order names its
currency as `AMD`, `amd` or not at all.

#### Scenario: a lower-case dram price in fractions {#billing/FR-1954/S1}
- **GIVEN** an order in `amd` whose total is 1050.50 dram
- **WHEN** the shop starts its payment through AmeriaBank
- **THEN** the start answers `amount_not_accepted` and the bank receives no call
