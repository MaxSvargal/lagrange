## ADDED Requirements

### Requirement: `model-access/FR-071` - a malformed price for unpriced models is warned at boot

When `OPENAI_COMPATIBLE_USD_PER_MTOK` is set but does not hold two non-negative numbers, the boot checks SHALL answer a warning that names the variable, the expected shape and that calls to unpriced models will be estimated. An unset variable SHALL NOT warn.

#### Scenario: a malformed value {#model-access/FR-071/S1}
- **GIVEN** `OPENAI_COMPATIBLE_USD_PER_MTOK` set to `0,5;1,5`
- **WHEN** the doctor runs
- **THEN** it prints a `warn` line naming the variable and the shape `<input>,<output>`, and the release still boots

#### Scenario: unset {#model-access/FR-071/S2}
- **GIVEN** the variable is unset
- **WHEN** the doctor runs
- **THEN** no line names the variable

### Requirement: `model-access/FR-072` - an estimated price is told

A call priced by estimate SHALL emit `[:lagrange, :model_access, :price, :estimated]` with the model and the price, and the first such call for a model on a node SHALL log a warning naming the model and the variable that would price it.

#### Scenario: two calls to one unpriced model {#model-access/FR-072/S1}
- **GIVEN** no deployment price and a model the catalog does not price
- **WHEN** two calls to that model complete
- **THEN** the telemetry event fires twice and one warning names the model and `OPENAI_COMPATIBLE_USD_PER_MTOK`
