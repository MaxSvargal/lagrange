# webhooks Specification

## Purpose
How the platform tells a tenant's own systems what happened, and how it
accepts events other systems send it. Outbound events are signed per
Standard Webhooks and delivered at least once to each subscribed endpoint.
Inbound events are verified, and each one is processed once. The resources
live in `Lagrange.Webhooks`; this prose carries only what the DSL cannot
say.

## Requirements

### Requirement: `webhooks/FR-001` — deliveries are signed per Standard Webhooks

Each outbound delivery SHALL carry three headers:
- `webhook-id`: the event id, the same on every attempt and replay;
- `webhook-timestamp`: Unix seconds at the attempt;
- `webhook-signature`: `v1,` followed by the base64 HMAC-SHA256, keyed by
  the base64-decoded part of the endpoint's `whsec_` secret, over
  `id.timestamp.body`.

Verification SHALL accept any one matching signature in a space-separated
list. It SHALL refuse a body that does not match, and a timestamp more
than five minutes from now.

#### Scenario: the published test vector signs and verifies {#webhooks/FR-001/S1}
- **WHEN** the Standard Webhooks test vector is signed (secret `whsec_MfKQ9r8GKYqrTwjUPD8ILPZIo2LaLaSw`, id `msg_p5jXN8AQM9LWM0D4loKWxJek`, timestamp `1614265330`, body `{"test": 2432232314}`)
- **THEN** the signature is `v1,g0hM9SsE+OTPJTGt/tmIKtSyZlE3uFJELVlNIOLJ1OE=`, and verifying it at that time succeeds

#### Scenario: a tampered or stale delivery is refused {#webhooks/FR-001/S2}
- **WHEN** the vector is verified with a changed body, or ten minutes after its timestamp
- **THEN** verification fails with a reason naming which

### Requirement: `webhooks/FR-002` — a tenant's endpoints take declared events at public addresses

A tenant SHALL register endpoints with a URL and the event types to
receive. The platform SHALL generate each endpoint's signing secret. An
endpoint SHALL belong to one tenant, and no other tenant SHALL be able to
read, change or replay it.

Only declared event types SHALL be subscribable:
- the engine's `run.completed`, `run.failed`, `gate.opened`,
  `gate.decided` and `artifact.recorded`;
- the platform events listed by configured catalogues.

A URL SHALL be refused when its host resolves to a loopback, private,
link-local, carrier-grade NAT, multicast or reserved address, IPv4 or
IPv6, or when its scheme is not http(s). The refusal SHALL say which
class of address caused it.

#### Scenario: an endpoint at a private address is refused {#webhooks/FR-002/S1}
- **WHEN** a tenant registers an endpoint at `https://127.0.0.1/hook`, at `https://10.0.0.8/hook`, or at a hostname that resolves to a private address
- **THEN** each registration is refused, the refusal names the address class, and no endpoint is stored

#### Scenario: one tenant cannot see another's endpoints {#webhooks/FR-002/S2}
- **WHEN** tenants A and B each register an endpoint, and a member of A lists endpoints
- **THEN** only A's endpoint is listed, and reading B's endpoint by id with A's scope finds nothing

#### Scenario: only declared event types can be subscribed {#webhooks/FR-002/S3}
- **WHEN** the declared event types are listed, and an endpoint is registered for `nope.happened`
- **THEN** the list holds the five engine event types, and the registration is refused naming the unknown type

### Requirement: `webhooks/FR-003` — each subscribed endpoint gets each event, at least once

Publishing an event for a tenant SHALL record one delivery for each
enabled endpoint of that tenant subscribed to the event's type, in the
publisher's transaction, and none for any other endpoint. A failed
attempt (a network error, a timeout, or a status outside 2xx) SHALL be
retried with exponentially growing delays. Each attempt's count and
response code SHALL be recorded on the delivery.

After a configured number of consecutive failed attempts, the endpoint
SHALL be disabled and the tenant's owners notified. A success SHALL reset
the count. The URL SHALL be checked again before every attempt; an
attempt to a refused address SHALL NOT be sent and SHALL fail with the
refusal. A delivery SHALL be replayable from admin and from the API under
the same event id.

#### Scenario: an unsubscribed endpoint gets nothing {#webhooks/FR-003/S1}
- **WHEN** a tenant has an endpoint for `run.failed` and one for `run.completed`, and `run.completed` is published
- **THEN** only the second endpoint has a delivery

#### Scenario: a failing endpoint is retried with backoff {#webhooks/FR-003/S2}
- **WHEN** the endpoint answers 500 to two attempts
- **THEN** the delivery records two attempts, response code 500, a status that is not delivered, and a later next attempt after the second failure than after the first

#### Scenario: repeated failures disable the endpoint {#webhooks/FR-003/S3}
- **WHEN** the endpoint fails as many consecutive attempts as configured
- **THEN** the endpoint is disabled, a notice to the tenant is recorded, and a further event records no delivery for it

#### Scenario: a URL that turns private is not called {#webhooks/FR-003/S4}
- **WHEN** an endpoint's host resolves to a private address at delivery time
- **THEN** no request is sent, and the attempt is recorded as failed with the refusal

#### Scenario: a delivery is replayed {#webhooks/FR-003/S5}
- **WHEN** a delivered event is replayed
- **THEN** the endpoint receives it again under the same `webhook-id`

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

### Requirement: `webhooks/FR-005` — any product receives its inbound sources

A product SHALL receive the webhooks of the inbound sources its
declaration lists through the framework's webhook route, with the
verification, single storage and status codes `webhooks/FR-004` sets.

#### Scenario: a second product takes a verified event and refuses an unknown source {#webhooks/FR-005/S1}
- **GIVEN** a product whose declaration lists one inbound source and not another
- **WHEN** the listed source posts a verified event twice, and the unlisted one posts
- **THEN** both posts of the listed source get `200` and one event is stored, and the unlisted source gets `404`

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
