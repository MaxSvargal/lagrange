# billing Specification

## Purpose
How the platform charges tenants: a recurring plan with an included token allowance, overage billed per token past it, and an external payment provider behind an interface the domain does not shape itself around.

## Requirements

### Requirement: `billing/FR-001` — the domain speaks to providers only through the provider interface

Every exchange with a payment provider (verifying and decoding a webhook, creating a customer, starting checkout, changing or cancelling a subscription, reporting usage, opening the billing portal) SHALL go through one provider interface. No billing record, action or screen SHALL name a provider-specific concept outside the provider's implementation and the per-provider references it stores. A provider's own ids SHALL be stored as references keyed by provider, so one plan can carry prices at more than one provider.

#### Scenario: a second provider needs no domain change {#billing/FR-001/S1}

- **WHEN** a test provider implementing the interface is configured in place of the first provider
- **THEN** checkout, webhook processing, subscription mirroring and usage reporting all work against it without any other change

### Requirement: `billing/FR-002` — a provider event is stored once and processed once

An inbound webhook SHALL be verified with the provider's signature before anything is stored. An unverifiable request SHALL be refused and nothing stored. A verified event SHALL be stored before it is acknowledged and processed after, asynchronously.

An event the platform already holds (same provider, same event id) SHALL be acknowledged and not processed again. Events SHALL be applied so that one arriving out of order never moves a subscription to an older state than one already applied.

A processing failure SHALL leave the event stored and retried. It SHALL NOT make the provider's delivery fail.

#### Scenario: a replayed event changes nothing {#billing/FR-002/S1}

- **WHEN** the same verified event is delivered twice
- **THEN** it is stored once and its effect is applied once

#### Scenario: an older event arriving late does not roll back {#billing/FR-002/S2}

- **WHEN** a subscription update from earlier arrives after a later one was applied
- **THEN** the subscription keeps the later state

#### Scenario: an unsigned webhook is refused {#billing/FR-002/S3}

- **WHEN** a webhook arrives with a missing or wrong signature
- **THEN** it is refused and no event is stored

### Requirement: `billing/FR-003` — the provider owns subscription state; the platform mirrors it

A tenant's subscription status, plan and current period SHALL change only by applying a provider event or the provider's response to a platform request. No operator or tenant action SHALL set them locally. An operator's change of plan, cancellation or credit SHALL be a request to the provider, and the local mirror SHALL change when the provider confirms it.

#### Scenario: an operator's plan change waits for the provider {#billing/FR-003/S1}

- **WHEN** an operator changes a tenant's plan from the admin
- **THEN** the provider is asked to change it
- **AND** the tenant's mirrored plan changes only once the provider's confirmation is applied

### Requirement: `billing/FR-004` — usage past the allowance is reported as overage, exactly once

For each subscribed tenant and billing period, the platform SHALL count the tokens of platform-funded consumption (`metering/FR-023`). Consumption funded by the tenant's own model credential SHALL NOT count.

Tokens up to the plan's allowance SHALL be covered by the plan. Tokens past it SHALL be reported to the provider as overage.

Reporting SHALL be incremental and idempotent. A report SHALL carry an idempotency key derived from the tenant, period and cumulative total, so re-running the reporter, or running it twice at once, never reports a token twice. Consumption recorded late for a period still open SHALL be reported in a later run. Consumption for a closed period SHALL be recorded as an accounting gap, not reported.

#### Scenario: re-running the reporter reports nothing new {#billing/FR-004/S1}

- **WHEN** the usage reporter runs twice with no new consumption between the runs
- **THEN** the provider receives no additional usage from the second run

#### Scenario: usage inside the allowance is not billed {#billing/FR-004/S2}

- **WHEN** a tenant's platform-funded tokens in a period stay below the plan's allowance
- **THEN** no overage is reported for that period

#### Scenario: own-credential usage is never billed {#billing/FR-004/S3}

- **WHEN** a tenant consumes tokens through their own model credential
- **THEN** those tokens count toward neither the allowance nor overage

### Requirement: `billing/FR-005` — a tenant pays and manages payment only at the provider

The platform SHALL NOT collect, store or display card numbers or bank details. Starting a subscription and changing payment details SHALL send the tenant to the provider's hosted checkout or billing portal and bring them back to studio settings. A tenant returning from checkout before the provider's event arrives SHALL see the change as pending, not failed.

#### Scenario: returning from checkout before the webhook {#billing/FR-005/S1}

- **WHEN** a tenant completes checkout and returns to studio settings before the provider's event is applied
- **THEN** the billing section shows the upgrade as pending

### Requirement: `billing/FR-006` — a failed payment does not cut a tenant off

A subscription that the provider marks past due SHALL keep its plan's terms until the provider cancels it. The tenant SHALL be told in studio settings that payment failed, with a link to the provider's portal. Losing paid terms SHALL happen only when the provider's cancellation is applied.

#### Scenario: past due keeps paid terms {#billing/FR-006/S1}

- **WHEN** a paid tenant's subscription becomes past due
- **THEN** the tenant's plan stays paid and studio settings shows the payment problem

### Requirement: `billing/FR-007` — provider credentials never leave the server or the environment

Provider API keys and webhook secrets SHALL be read from the environment at runtime and SHALL NOT be written to the database, a log line, an error message or an admin screen. A deployment with no provider configured SHALL run with billing off: every tenant keeps the plan they have, and the billing sections say billing is not available.

#### Scenario: billing off without provider keys {#billing/FR-007/S1}

- **WHEN** the platform starts with no provider configured
- **THEN** it serves normally, no usage is reported, and studio settings says billing is not available

### Requirement: `billing/FR-008` — the price list is four named plans with a price, an allowance and features

The platform SHALL sell four plans, named in one place and in this order:
Free, Pro, Business and Enterprise. Every list of plans the platform shows or
validates SHALL be that list.

Seeding the price list SHALL write each of the four plans with its monthly
price, its allowance and its features. Enterprise SHALL carry no list price;
it is sold by contact. The allowance SHALL be stated in credits, and a credit
SHALL be a fixed number of metered tokens, so the allowance a person reads
and the tokens the meter counts are the same quantity. Provider references
SHALL be left for the operator to fill, and a value the operator filled
SHALL survive a later seed that leaves it empty.

#### Scenario: seeding twice leaves the four plans once {#billing/FR-008/S1}

- **WHEN** the price list is seeded twice
- **THEN** there is one row for each of Free, Pro, Business and Enterprise
- **AND** each carries the seed file's price, allowance and features

#### Scenario: Enterprise has no list price {#billing/FR-008/S2}

- **WHEN** the price list is seeded
- **THEN** Free costs nothing, Pro and Business carry a monthly price
- **AND** Enterprise carries none

### Requirement: `billing/FR-009` — a free tenant is offered the paid plans with their price, and Enterprise by contact

The organization settings page SHALL show a free tenant every paid plan of
the price list in order, each with its monthly price and its allowance in
credits. Enterprise SHALL be offered as "contact us", not as a checkout.

#### Scenario: the settings page lists the plans {#billing/FR-009/S1}

- **WHEN** an owner of a free tenant opens the organization settings
- **THEN** Pro and Business are offered with their monthly price and credits
- **AND** Enterprise is offered as "contact us"

### Requirement: `billing/FR-010` — image credits draw on the same allowance and the same overage as agent tokens

A tenant SHALL have one allowance per period and one overage. Image generation's
credits (`metering/FR-027`) SHALL be converted to tokens at the plan's tokens
per credit and counted with platform-funded agent tokens against the plan's
included tokens. Usage past the allowance SHALL be reported through the same
overage meter, under the same once-only rule (`billing/FR-004`).

The platform SHALL state the dollar value of one credit beside the plans
themselves, as data an operator changes by deploying it. Each image model's
prices and markup SHALL be operator-edited, versioned rows. Publishing a new
version SHALL keep the previous one readable.

#### Scenario: images push a tenant into overage {#billing/FR-010/S1}

- **GIVEN** a Pro tenant whose agent tokens in the period are 50,000 short of
  the allowance
- **WHEN** it records image generation worth 2 credits
- **THEN** the next report sends 50,000 tokens of overage, and a re-run sends
  nothing more

### Requirement: `billing/FR-012` — one rule says whether a Stripe key moves real money

Every place the platform or a generated application decides whether a Stripe
secret key is live MUST reach the same answer, from one function. A key
beginning `sk_live_` or `rk_live_` is live; one beginning `sk_test_` or
`rk_test_` is test; any other value is not a secret key.

A value that is not a secret key MUST be kept as the person entered it and MUST
NOT be used to call Stripe. Payments MUST read as not set up, and the settings
MUST say what the value looks like (a publishable key, a webhook secret, or
neither) and what to paste instead.

#### Scenario: a pasted publishable key is named, not used {#billing/FR-012/S1}

- **WHEN** a person saves `pk_live_…` as the Stripe secret key
- **THEN** the value is kept
- **AND** checkout says payments are not set up and calls no Stripe API
- **AND** the settings say it is a publishable key and ask for the secret key

#### Scenario: every caller agrees {#billing/FR-012/S2}

- **WHEN** any string is classified by the platform's settings, its webhook
  registration and a generated application's checkout
- **THEN** all three give the same answer

### Requirement: `billing/FR-011` — a Stripe signature is verified one way, everywhere

The platform's billing webhook and every generated application's payments
webhook MUST verify Stripe's signature with the same function. A signature
MUST be refused when no `v1` value matches the HMAC-SHA256 of the timestamp and
the raw body, or when its timestamp is more than 300 seconds old. A timestamp
ahead of the receiver's clock MUST NOT by itself refuse the event.

A refused event MUST change nothing, and the reason (missing header, malformed
header, stale, mismatched) MUST be logged without the body or the secret.

#### Scenario: a replayed event is refused in both places {#billing/FR-011/S1}

- **WHEN** an event signed 301 seconds ago reaches the platform's billing
  webhook or an application's payments webhook
- **THEN** both refuse it and change nothing

#### Scenario: clock skew does not drop a real event {#billing/FR-011/S2}

- **WHEN** a correctly signed event carries a timestamp 60 seconds ahead of the
  receiver's clock
- **THEN** it is accepted
