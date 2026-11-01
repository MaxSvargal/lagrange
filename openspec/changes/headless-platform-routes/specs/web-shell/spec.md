## ADDED Requirements

### Requirement: `web-shell/FR-411` — a product chooses how the platform's routes render

The platform's route call SHALL accept the product's layouts, its auth overrides and a list of route groups to leave out. Without options, it SHALL mount what it mounts today.

#### Scenario: a product's layout {#web-shell/FR-411/S1}
- **WHEN** a product passes its own layouts and requests the sign-in page
- **THEN** the page renders inside that layout, and it still signs a user in

#### Scenario: a group left out {#web-shell/FR-411/S2}
- **WHEN** a product leaves out `:organizations`
- **THEN** that route answers not found, and the rest still answer

#### Scenario: no options {#web-shell/FR-411/S3}
- **WHEN** a product calls with only its product
- **THEN** the route table equals today's
