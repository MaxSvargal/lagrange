## ADDED Requirements

### Requirement: `webhooks/FR-006` — inbound events are verified, then processed once

Each inbound source SHALL implement `Lagrange.Webhooks.Inbound`: a key,
verification of the raw body and headers against the source's secret,
normalization of the payload, its idempotency key, and the handling of a
normalized event. Receiving SHALL verify first. An unverified delivery
SHALL be refused and nothing stored. A verified delivery SHALL be
recorded under its source and idempotency key, and its handling recorded
as an effect, in one transaction. A delivery whose key was already
recorded SHALL be acknowledged and not handled again.

#### Scenario: an event delivered twice is processed once {#webhooks/FR-006/S1}
- **WHEN** one verified inbound event is received twice and the effects run
- **THEN** the first receipt is accepted, the second reports a duplicate, and the source handles the event once

#### Scenario: an unverified event is refused {#webhooks/FR-006/S2}
- **WHEN** an inbound event arrives with a wrong signature
- **THEN** it is refused as unverified and nothing is recorded or handled

## MODIFIED Requirements

### Requirement: `webhooks/FR-005` — any product receives its inbound sources

A product SHALL receive the webhooks of the inbound sources its
declaration lists through the framework's webhook route, with the
verification, single storage and status codes `webhooks/FR-006` sets.

#### Scenario: a second product takes a verified event and refuses an unknown source {#webhooks/FR-005/S1}
- **GIVEN** a product whose declaration lists one inbound source and not another
- **WHEN** the listed source posts a verified event twice, and the unlisted one posts
- **THEN** both posts of the listed source get `200` and one event is stored, and the unlisted source gets `404`

## REMOVED Requirements

### Requirement: `webhooks/FR-004` — inbound events are verified, then processed once

**Reason**: its scenario S3 names a Stripe inbound source in billing that the framework no longer has, so no test can drive it (SCR-001, decided by the owner on 2026-11-05).

**Migration**: the requirement's text and its scenarios S1 and S2 continue word for word as `webhooks/FR-006`; tests keyed `webhooks/FR-004/S1` and `S2` are keyed `webhooks/FR-006/S1` and `S2` in the archive commit.
