## ADDED Requirements

### Requirement: `testing/FR-1171` - the telemetry rule reads no product configuration

The events that `Lagrange.Observability.Catalog.events/0` lists to the telemetry
source rule SHALL NOT depend on the configured product, so the rule gives its
verdict in a VM where `config :lagrange_kernel, :product` is not set.

#### Scenario: no product is configured {#testing/FR-1171/S1}
- **GIVEN** a VM where `:product` under `:lagrange_kernel` is not set
- **WHEN** `Lagrange.Observability.Catalog.events/0` is called
- **THEN** it returns the platform's hand-written events and the verification event, and raises nothing
