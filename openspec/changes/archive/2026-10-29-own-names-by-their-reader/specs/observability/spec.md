## ADDED Requirements

### Requirement: `observability/FR-011` — internal telemetry names are the framework's

Span names, span attribute names and telemetry event names the framework
emits SHALL carry the `lagrange.` prefix and SHALL NOT vary by product. The
product SHALL be identified by the `service.name` resource attribute.

#### Scenario: a span names the framework {#observability/FR-011/S1}
- **WHEN** a run's model step is traced under the axonn release
- **THEN** its span name starts with `lagrange.` and the resource's `service.name` is the product's name

#### Scenario: the egress allowlist follows {#observability/FR-011/S2}
- **WHEN** an attribute named `lagrange.run.id` is set on a span
- **THEN** the exporter keeps it, and an `axonn.`-prefixed attribute set by framework code is not emitted
- **AND** for the pin that renames it, the exporter also emits it as `axonn.run.id`
