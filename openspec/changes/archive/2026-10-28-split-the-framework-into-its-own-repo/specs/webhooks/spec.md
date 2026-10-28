## MODIFIED Requirements

### Requirement: `webhooks/FR-004` — inbound events are verified, then processed once

Each inbound source SHALL implement `Lagrange.Webhooks.Inbound`: a key,
verification of the raw body and headers against the source's secret,
normalization of the payload, its idempotency key, and the handling of a
normalized event. Receiving SHALL verify first. An unverified delivery
SHALL be refused and nothing stored. A verified delivery SHALL be
recorded under its source and idempotency key, and its handling recorded
as an effect, in one transaction. A delivery whose key was already
recorded SHALL be acknowledged and not handled again.

#### Scenario: an event delivered twice is processed once {#webhooks/FR-004/S1}
- **WHEN** one verified inbound event is received twice and the effects run
- **THEN** the first receipt is accepted, the second reports a duplicate, and the source handles the event once

#### Scenario: an unverified event is refused {#webhooks/FR-004/S2}
- **WHEN** an inbound event arrives with a wrong signature
- **THEN** it is refused as unverified and nothing is recorded or handled

#### Scenario: billing's provider is an inbound source {#webhooks/FR-004/S3}
- **WHEN** billing's Stripe provider is asked for its source key and an event's idempotency key
- **THEN** it implements the behaviour, its key is `stripe`, and the idempotency key is the provider's event id
