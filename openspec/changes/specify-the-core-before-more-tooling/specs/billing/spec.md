## MODIFIED Requirements

### Requirement: `billing/FR-001` — the domain speaks to providers only through the provider interface

Every exchange with a payment provider SHALL go through the payments
package's one provider interface. That covers:

- verifying and decoding a notification;
- starting a checkout that saves a payment method;
- ending a checkout that is still open, through the optional `cancel/1`
  callback;
- charging a saved method;
- reading a payment;
- refunding.

`cancel/1` SHALL be optional. Stripe SHALL expire the Checkout Session,
and AmeriaBank and YooKassa SHALL cancel the order. A provider that does
not implement it SHALL leave its checkout to expire, and the platform's
own abandon of that checkout (`billing/FR-016`) SHALL be the whole of
ending it.

Subscriptions, renewal and plan change are not here: the platform spec owns
them.

No billing record, action or screen SHALL name a provider-specific concept
outside the provider's implementation and the per-provider references it
stores. A provider's own ids SHALL be stored as references keyed by
provider.

#### Scenario: a second provider needs no domain change {#billing/FR-001/S1}

- **WHEN** a test provider implementing the interface is configured in place of the first provider
- **THEN** checkout that saves a method, notification processing, a charge of the saved method, reading a payment and refund all work against it without any other change

#### Scenario: each provider ends an open checkout its own way {#billing/FR-001/S2}

- **WHEN** an open checkout is ended through Stripe, AmeriaBank, YooKassa, and a provider that does not implement `cancel/1`
- **THEN** Stripe's Checkout Session is expired, AmeriaBank's and YooKassa's orders are canceled, and the last provider is asked nothing and reports no error

### Requirement: `billing/FR-009` — a free tenant is offered the paid plans with their price, and Enterprise by contact

`Lagrange.Billing.plan_choices/1` SHALL give a tenant every plan of the
price list in order, each with its monthly price and its allowance in
credits, and each marked `:current` (the tenant's own plan), `:upgrade`,
`:downgrade` or `:contact` (a plan sold by contact). The organization
settings page SHALL show a tenant those choices. The public pricing page
SHALL show a visitor the same plans (`studio/FR-437`). Enterprise SHALL be
offered as "contact us", not as a checkout.

#### Scenario: the settings page lists the plans {#billing/FR-009/S1}
- **WHEN** an owner of a free tenant opens the organization settings
- **THEN** Pro and Business are offered with their monthly price and credits
- **AND** Enterprise is offered as "contact us"

#### Scenario: a subscribed tenant sees every plan {#billing/FR-009/S2}
- **WHEN** a Pro tenant's plan choices are read
- **THEN** Pro is marked `:current`, Business `:upgrade`, Free `:downgrade`, and Enterprise `:contact`

### Requirement: `billing/FR-016` — an organization has at most one live subscription and one open checkout

The platform SHALL NOT open a checkout for an organization that holds a subscription at the provider in a live state (active, past due, trialing, or awaiting its first payment). The person who asked SHALL be told the organization already has a subscription and be told that a plan is changed in the studio's billing section. Nothing SHALL be created at the provider for the refused request.

Opening a checkout for an organization that already has an unfinished checkout SHALL give the person that same checkout when it is for the same plan, and SHALL end the earlier checkout and open a new one when it is for another plan. Ending a checkout SHALL abandon it in the platform and SHALL ask its provider to end it through `cancel/1` when the provider implements it (`billing/FR-001`). A payment that still reaches an abandoned checkout SHALL be refunded, SHALL start no subscription, and SHALL be recorded on the checkout with the reason. Two requests at once SHALL NOT yield two open checkouts.

#### Scenario: a subscribed organization is not sent to pay again {#billing/FR-016/S1}

- **WHEN** a member presses Upgrade for an organization that has an active subscription (from a page opened before it was paid)
- **THEN** no checkout is created at the provider, and the member is told the organization already has a subscription and pointed to the billing section

#### Scenario: the same plan reuses the open checkout {#billing/FR-016/S2}

- **WHEN** a second member presses Upgrade for the plan whose checkout the organization already has open
- **THEN** the second member is sent to that same checkout and no second one is created

#### Scenario: another plan replaces the open checkout {#billing/FR-016/S3}

- **WHEN** a member presses Upgrade for a different plan while the organization has a checkout open for another, and the earlier checkout is then paid
- **THEN** the earlier checkout is abandoned and its provider is asked to end it through `cancel/1`, a new one is opened for the chosen plan, and the payment that reaches the earlier checkout is refunded and starts no subscription

#### Scenario: two presses at once open one checkout {#billing/FR-016/S4}

- **WHEN** two members press Upgrade for the same plan at the same moment
- **THEN** the provider holds one open checkout for the organization afterwards, and both members are sent to it
