## ADDED Requirements

### Requirement: `deployment/FR-234` — the edge asks a slot the platform's serving path

The route the platform writes for a product's release slots SHALL check
each slot's health at `/_lagrange/serving`. A slot on any release that
answers that path SHALL be balanced, so a rollback to the previous pin
still receives traffic.

#### Scenario: the slot route checks the platform's path {#deployment/FR-234/S1}
- **WHEN** the platform writes the edge route for a product with two release slots
- **THEN** the route's active health check asks `/_lagrange/serving`, and no part of the route names `/_axonn/serving`
