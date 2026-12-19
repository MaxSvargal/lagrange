## ADDED Requirements

### Requirement: `platform/FR-374` - one flag per change hides its unfinished parts

`Lagrange.Unfinished.shown?/1` SHALL take a change id and answer whether the
change's user-visible parts are shown, reading `:unfinished` under
`:lagrange_kernel` through `Lagrange.Config`: `:shown` shows every change,
`:hidden` none, a list of change ids those listed. With no value it SHALL
answer false. The product generator SHALL write `:shown` into a new product's
`config/test.exs` and `config/dev.exs`. The helper SHALL NOT read the OpenSpec
tree.

#### Scenario: prod and test defaults {#platform/FR-374/S1}
- **GIVEN** no `:unfinished` value, then `:shown`, then `["build-report-engine"]`
- **WHEN** `shown?("build-report-engine")` and `shown?("other")` are read
- **THEN** both are false, then both true, then only the first is true

#### Scenario: a test turns it off {#platform/FR-374/S2}
- **GIVEN** a test whose config says `:shown`
- **WHEN** it sets `:unfinished` to `:hidden` with the test kit's `with_config/2`
- **THEN** `shown?/1` answers false in that test alone
