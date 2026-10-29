## ADDED Requirements

### Requirement: `platform/FR-077` — a product that does not register billing runs no billing work

A product whose declaration does not register `Lagrange.Billing.Extension`
SHALL start no billing queue, schedule or webhook route, SHALL refuse to
seed plans with an error naming the extension, and SHALL answer a payment
provider's webhook with a status the provider retries.

#### Scenario: an opted-out product starts no billing work {#platform/FR-077/S1}
- **WHEN** a product declares `extensions do extension Lagrange.ModelAccess.Extension end`
- **THEN** no `billing_events` queue and no billing cron start
- **AND** a product with no `extensions` section starts both, as today

#### Scenario: seeding plans without billing is refused {#platform/FR-077/S2}
- **WHEN** `mix lagrange.billing.seed_plans` runs in a product that does not register billing
- **THEN** it exits non-zero naming `Lagrange.Billing.Extension`
- **AND** no plan row is written

#### Scenario: a Stripe event to an opted-out product is retried, not lost {#platform/FR-077/S3}
- **WHEN** Stripe posts to `/webhooks/stripe` on a product that does not register billing
- **THEN** the product answers 404 and stores nothing
