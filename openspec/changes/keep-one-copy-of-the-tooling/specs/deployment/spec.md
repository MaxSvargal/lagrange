## ADDED Requirements

### Requirement: `deployment/FR-124` — a product extends the deploy without copying it

The deploy command SHALL run a product's declared hooks at fixed points and SHALL accept that product's declared options. A product SHALL NOT need its own copy of the script to add steps.

#### Scenario: a hook runs {#deployment/FR-124/S1}
- **WHEN** a product declares a hook before the release starts
- **THEN** a deploy runs it at that point, and a failing hook stops the deploy

#### Scenario: no hooks {#deployment/FR-124/S2}
- **WHEN** a product declares none
- **THEN** the deploy behaves as the package script does today
