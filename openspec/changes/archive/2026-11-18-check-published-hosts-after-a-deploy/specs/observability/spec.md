## ADDED Requirements

### Requirement: `observability/FR-013` - an empty prefix reads every firing alert

The `:firing` read of `Lagrange.Observability.Alert` SHALL accept the empty string as its prefix and return every firing alert, so a caller asking for all of them does not fail.

#### Scenario: the empty prefix returns a firing alert {#observability/FR-013/S1}
- **GIVEN** a firing alert
- **WHEN** `Lagrange.Observability.firing_alerts!("", authorize?: false)` reads
- **THEN** the alert is in the result and no argument error is raised
