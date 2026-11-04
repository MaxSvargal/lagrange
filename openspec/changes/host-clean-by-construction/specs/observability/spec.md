## ADDED Requirements

### Requirement: `observability/FR-012` — an alert declares how it resolves

Code that fires an alert SHALL declare that it resolves either when the firing code sees its condition clear, or as a notice. The platform SHALL resolve a notice once its operator notification has been delivered, without sending a second one. The gate SHALL fail framework or product code that fires an alert without declaring how it resolves.

#### Scenario: a notice after delivery {#observability/FR-012/S1}
- **GIVEN** an alert fired as a notice
- **WHEN** its operator notification has been delivered and the next sweep runs
- **THEN** the alert reads resolved and no second notification goes out

#### Scenario: a notice whose delivery is still pending {#observability/FR-012/S2}
- **GIVEN** an alert fired as a notice whose notification has not been delivered
- **WHEN** the sweep runs
- **THEN** the alert stays firing

#### Scenario: a condition alert {#observability/FR-012/S3}
- **GIVEN** an alert that resolves by condition
- **WHEN** the sweep runs after its notification was delivered
- **THEN** it stays firing until the code that fired it resolves it

#### Scenario: an undeclared fire {#observability/FR-012/S4}
- **WHEN** framework or product code fires an alert without declaring how it resolves
- **THEN** the gate fails naming the file and line
