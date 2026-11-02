## MODIFIED Requirements

### Requirement: `billing/FR-030` — the tenant chooses the provider, and a subscription stays with it

Every checkout SHALL offer each provider that is configured and either takes
the listed currency or has a rate for it, in the operator's order, and SHALL
start the payment through the provider the tenant chose. A subscription's
renewals and plan changes SHALL go through the provider it started with,
for as long as that provider is configured. A tenant whose provider is no
longer configured SHALL be offered the remaining providers at the next
payment.

#### Scenario: the chosen provider takes the payment {#billing/FR-030/S1}
- **WHEN** Stripe and AmeriaBank are both configured and a tenant chooses AmeriaBank for Pro
- **THEN** the payment starts at AmeriaBank, and the subscription's renewals go to AmeriaBank

#### Scenario: a provider without configuration is not offered {#billing/FR-030/S2}
- **WHEN** only AmeriaBank is configured
- **THEN** the checkout offers AmeriaBank alone, already chosen

#### Scenario: one product answers for the offer {#billing/FR-030/S3}
- **WHEN** a running product declares a provider and a currency
- **THEN** the offer reads both from that product, and a single-product release gets the same answer as before
