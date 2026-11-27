## ADDED Requirements

### Requirement: `webhooks/FR-007` - an endpoint's signing secrets are encrypted at rest

An endpoint's signing secret and its previous secret SHALL be stored as
declared secrets (`platform/FR-279`). Endpoints registered before this
requirement SHALL be encrypted in place on upgrade, and each SHALL sign its
next delivery with the same secret it had before. The secret SHALL still be
shown once on registration and on rotation, and never again.

#### Scenario: an old endpoint keeps its signature {#webhooks/FR-007/S1}
- **GIVEN** an endpoint registered with a clear-text secret before the upgrade
- **WHEN** the upgrade runs and the endpoint receives its next delivery
- **THEN** its stored secret holds no plaintext, and the delivery's signature verifies with the secret the subscriber was shown at registration

#### Scenario: rotation still shows the new secret once {#webhooks/FR-007/S2}
- **WHEN** an owner rotates an endpoint's secret
- **THEN** the rotation's result shows the new secret, a later read of the endpoint shows neither secret, and the previous secret still verifies until it expires
