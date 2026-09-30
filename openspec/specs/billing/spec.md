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
