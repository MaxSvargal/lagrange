# billing Specification

## Purpose
How the platform charges tenants: a recurring plan with an included token allowance, overage billed per token past it, and an external payment provider behind an interface the domain does not shape itself around.

## Requirements

### Requirement: `billing/FR-001` — the domain speaks to providers only through the provider interface

Every exchange with a payment provider SHALL go through the payments
package's one provider interface. That covers:

- verifying and decoding a notification;
- starting a checkout that saves a payment method;
- charging a saved method;
- reading a payment;
- refunding.

Subscriptions, renewal and plan change are not here: the platform spec owns
them.

No billing record, action or screen SHALL name a provider-specific concept
outside the provider's implementation and the per-provider references it
stores. A provider's own ids SHALL be stored as references keyed by
provider.

#### Scenario: a second provider needs no domain change {#billing/FR-001/S1}

- **WHEN** a test provider implementing the interface is configured in place of the first provider
- **THEN** checkout that saves a method, notification processing, a charge of the saved method, reading a payment and refund all work against it without any other change

### Requirement: `billing/FR-002` — a provider event is stored once and processed once

An inbound payment notification SHALL be verified with the provider's signature before anything is acted on. An unverifiable request SHALL be refused and nothing recorded. A verified notification SHALL be confirmed by reading the payment from the provider, and only the read payment SHALL be applied.

A payment already applied SHALL be acknowledged and not applied again.

A processing failure SHALL NOT make the provider's delivery fail.

#### Scenario: a replayed event changes nothing {#billing/FR-002/S1}

- **WHEN** the same verified notification is delivered twice
- **THEN** its effect is applied once

#### Scenario: an older event arriving late does not roll back {#billing/FR-002/S2}

- **WHEN** a notification for a payment already applied arrives after a later payment was applied
- **THEN** the subscription keeps the later state

#### Scenario: an unsigned webhook is refused {#billing/FR-002/S3}

- **WHEN** a webhook arrives with a missing or wrong signature
- **THEN** it is refused and nothing is recorded

### Requirement: `billing/FR-003` — the platform owns subscription state; the provider moves money

A tenant's subscription status, plan and current period SHALL be the
platform's own records. They SHALL change only by a platform action:

- a checkout confirmed paid by the provider's notification or by reading
  the payment;
- a renewal charge;
- a plan change;
- a cancellation;
- the failed-payment schedule.

A provider SHALL be asked to take or return money, never to hold a
subscription. A change that moves money SHALL take effect when the payment
is confirmed paid. An operator's change of plan, cancellation or credit
SHALL go through the same actions as the tenant's.

#### Scenario: an operator's plan change waits for the provider {#billing/FR-003/S1}

- **WHEN** an operator upgrades a tenant's plan from the admin
- **THEN** the prorated difference is charged to the tenant's saved method
- **AND** the plan changes only once that charge is confirmed paid, and a declined charge leaves the plan as it was with the reason shown

#### Scenario: renewal, plan change and overage work against a second provider {#billing/FR-003/S2}

- **WHEN** a test provider implementing the interface is configured in place of the first provider
- **THEN** renewal, plan change and overage all work against it without any other change

### Requirement: `billing/FR-004` — usage past the allowance is charged as overage, exactly once

For each subscribed tenant and billing period, the platform SHALL count the
tokens of platform-funded consumption (`metering/FR-023`). Consumption
funded by the tenant's own model credential SHALL NOT count.

Tokens up to the plan's allowance SHALL be covered by the plan. When a
period closes, the tokens past it SHALL be priced at the plan's overage
rate in the subscription's currency. The amount SHALL be added as its own
line to the renewal charge for the next period, or charged alone when the
subscription ends.

Charging SHALL be idempotent. The charge's key SHALL be derived from the
subscription, the period and the attempt, so running renewal again, or
twice at once, never charges a period twice. Consumption recorded for a
period after it closed SHALL be recorded as an accounting gap, not charged.

#### Scenario: re-running the reporter reports nothing new {#billing/FR-004/S1}

- **WHEN** renewal runs twice for a period whose charge was confirmed paid
- **THEN** the provider receives no second charge

#### Scenario: usage inside the allowance is not billed {#billing/FR-004/S2}

- **WHEN** a tenant's platform-funded tokens in a period stay below the plan's allowance
- **THEN** the renewal charge carries no overage line

#### Scenario: own-credential usage is never billed {#billing/FR-004/S3}

- **WHEN** a tenant consumes tokens through their own model credential
- **THEN** those tokens count toward neither the allowance nor overage

### Requirement: `billing/FR-005` — a tenant pays and manages payment only at the provider

The platform SHALL NOT collect, store or display card numbers or bank
details. Starting a subscription SHALL send the tenant to the provider's
hosted payment page and bring them back to studio settings. The payment
method SHALL be saved, at the provider and never by the platform, only when
the provider keeps cards; otherwise the subscription is prepaid
(`billing/FR-029`). A tenant who pays and returns before the payment is
confirmed SHALL see the change as pending, not failed. A tenant who leaves
without paying SHALL be brought back to studio settings showing the plan
they had and the way to upgrade, with no pending notice, and reloading that
page SHALL show the same.

#### Scenario: returning from checkout before the webhook {#billing/FR-005/S1}
- **WHEN** a tenant completes checkout and returns to studio settings before the provider's notification is applied
- **THEN** the billing section shows the upgrade as pending

#### Scenario: leaving checkout without paying {#billing/FR-005/S2}
- **WHEN** a tenant on a free plan leaves the provider's checkout without paying and lands back in studio settings
- **THEN** the billing section shows the free plan and the way to upgrade, with no pending notice, and after a reload shows the same

#### Scenario: a provider that keeps no cards saves nothing {#billing/FR-005/S3}
- **WHEN** a tenant subscribes through a provider that keeps no cards and pays on its page
- **THEN** the subscription is active with no saved method, and nothing the platform stores names a card

### Requirement: `billing/FR-006` — a failed payment does not cut a tenant off

A subscription whose renewal charge is declined SHALL become past due and
keep its plan's terms. The platform SHALL retry the charge one day later,
then three days later, then when the grace period ends seven days after
the period it is renewing began, each under a new attempt key. A charge
the provider says needs the customer's confirmation SHALL give the tenant
the provider's link instead of a retry. The tenant SHALL be told in studio
settings that payment failed, with the way to pay or change the method at
the provider. Losing paid terms SHALL happen only when the grace period
ends unpaid.

#### Scenario: past due keeps paid terms {#billing/FR-006/S1}

- **WHEN** a paid tenant's renewal charge is declined
- **THEN** the tenant's plan stays paid, studio settings shows the payment problem, and a retry is scheduled

### Requirement: `billing/FR-007` — provider credentials never leave the server or the environment

Provider API keys and webhook secrets SHALL be read from the environment at runtime and SHALL NOT be written to the database, a log line, an error message or an admin screen. A deployment with no provider configured SHALL run with billing off: every tenant keeps the plan they have, and the billing sections say billing is not available.

#### Scenario: billing off without provider keys {#billing/FR-007/S1}

- **WHEN** the platform starts with no provider configured
- **THEN** it serves normally, no usage is reported, and studio settings says billing is not available

### Requirement: `billing/FR-008` — the price list is the product's named plans, each with prices, an allowance and features

A product SHALL sell the plans it seeds, named in one place and in its
order. Every list of plans the platform shows or validates for that
product SHALL be that list. The app builder seeds Free, Pro, Business and
Enterprise, in that order.

Seeding the price list SHALL write each plan with:

- its price in each currency it is sold in;
- its allowance;
- its features.

A plan sold by contact SHALL carry no list price. The allowance SHALL be
stated in credits, and a credit SHALL be a fixed number of metered tokens,
so the allowance a person reads and the tokens the meter counts are the
same quantity. Provider references SHALL be left for the operator to fill,
and a value the operator filled SHALL survive a later seed that leaves it
empty.

A plan sold by contract MAY carry no allowance: it then has no included
credits and no hard limit (`metering/FR-036`), and its usage is billed by its
contract after the period.

#### Scenario: seeding twice leaves the four plans once {#billing/FR-008/S1}

- **WHEN** the builder's price list is seeded twice
- **THEN** there is one row for each of Free, Pro, Business and Enterprise
- **AND** each carries the seed file's prices, allowance and features

#### Scenario: Enterprise has no list price {#billing/FR-008/S2}

- **WHEN** the builder's price list is seeded
- **THEN** Free costs nothing, Pro and Business carry a monthly price
- **AND** Enterprise carries none

#### Scenario: a plan with no allowance has no hard limit {#billing/FR-008/S3}

- **WHEN** a tenant on a plan seeded with no allowance has used any number of credits this period
- **THEN** it is not at its hard limit

### Requirement: `billing/FR-009` — a free tenant is offered the paid plans with their price, and Enterprise by contact

The organization settings page SHALL show every tenant every plan of the
price list in order, each with its monthly price and its allowance in
credits, with the tenant's own plan marked and each other plan offered as
an upgrade or a downgrade. The public pricing page SHALL show a visitor the
same plans (`studio/FR-437`). Enterprise SHALL be offered as "contact us",
not as a checkout.

#### Scenario: the settings page lists the plans {#billing/FR-009/S1}
- **WHEN** an owner of a free tenant opens the organization settings
- **THEN** Pro and Business are offered with their monthly price and credits
- **AND** Enterprise is offered as "contact us"

#### Scenario: a subscribed tenant sees every plan {#billing/FR-009/S2}
- **WHEN** an owner of a Pro tenant opens the organization settings
- **THEN** Pro is marked as the current plan, Business is offered as an upgrade, Free as a downgrade, and Enterprise as "contact us"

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

### Requirement: `billing/FR-016` — an organization has at most one live subscription and one open checkout

The platform SHALL NOT open a checkout for an organization that holds a subscription at the provider in a live state (active, past due, trialing, or awaiting its first payment). The person who asked SHALL be told the organization already has a subscription and be told that a plan is changed in the studio's billing section. Nothing SHALL be created at the provider for the refused request.

Opening a checkout for an organization that already has an unfinished checkout SHALL give the person that same checkout when it is for the same plan, and SHALL end the earlier checkout and open a new one when it is for another plan. Two requests at once SHALL NOT yield two open checkouts.

#### Scenario: a subscribed organization is not sent to pay again {#billing/FR-016/S1}

- **WHEN** a member presses Upgrade for an organization that has an active subscription (from a page opened before it was paid)
- **THEN** no checkout is created at the provider, and the member is told the organization already has a subscription and pointed to the billing section

#### Scenario: the same plan reuses the open checkout {#billing/FR-016/S2}

- **WHEN** a second member presses Upgrade for the plan whose checkout the organization already has open
- **THEN** the second member is sent to that same checkout and no second one is created

#### Scenario: another plan replaces the open checkout {#billing/FR-016/S3}

- **WHEN** a member presses Upgrade for a different plan while the organization has a checkout open for another
- **THEN** the earlier checkout is ended at the provider and a new one is opened for the chosen plan

#### Scenario: two presses at once open one checkout {#billing/FR-016/S4}

- **WHEN** two members press Upgrade for the same plan at the same moment
- **THEN** the provider holds one open checkout for the organization afterwards, and both members are sent to it

### Requirement: `billing/FR-022` — a product sells credit packs, and a paid pack is a grant

A product SHALL sell the credit packs it seeds. Each pack has a key, a
number of credits, a price per currency and a validity in months. Buying
a pack SHALL go through the product's provider, on its hosted payment
page. When the payment is confirmed paid, the platform SHALL create
exactly one grant for the tenant, holding:

- the credits bought;
- the credits left;
- the date it expires;
- the payment that paid for it.

A payment confirmed twice SHALL still make one grant. A pack with no
price in the product's currency SHALL NOT be offered.

#### Scenario: a confirmed payment makes one grant {#billing/FR-022/S1}
- **WHEN** a tenant buys a 1,000-credit pack and the provider's notification arrives twice
- **THEN** the tenant has one grant of 1,000 credits, expiring at the end of the pack's validity

### Requirement: `billing/FR-023` — credits are spent from the allowance, then grants by expiry, then overage

A tenant's consumption in a period SHALL be drawn, in order, from:

1. its plan's included credits;
2. its unexpired grants, the soonest-expiring first;
3. overage, where its plan bills overage.

A grant's credits left SHALL never go below zero. An expired grant's
credits left SHALL no longer count. Buying a pack while a run is parked at
`:budget_reached` SHALL lift that gate, recorded as a lift by purchase
(`metering/FR-037`), and the run SHALL continue.

#### Scenario: grants are spent soonest-expiring first {#billing/FR-023/S1}
- **WHEN** a tenant past its allowance holds grants expiring in March and in June, and spends 100 credits
- **THEN** the March grant's credits left fall by 100 and the June grant's are unchanged

#### Scenario: a purchase resumes a parked run {#billing/FR-023/S2}
- **WHEN** a run is parked at `:budget_reached` and the tenant buys a pack
- **THEN** the gate is lifted with the purchase as its reason and the run continues

### Requirement: `billing/FR-025` — a refunded pack takes back only its unspent credits

Refunding a pack's payment SHALL reduce its grant's credits left to zero
and record the refund on the grant. Credits already spent from it SHALL
stay spent and SHALL NOT be charged again. An operator's refund SHALL
require a reason.

#### Scenario: a partly spent pack is refunded {#billing/FR-025/S1}
- **WHEN** an operator refunds a 1,000-credit pack of which 300 credits are spent, giving a reason
- **THEN** the grant has 0 credits left, the refund and its reason are recorded, and the tenant's consumption is unchanged

### Requirement: `billing/FR-020` — a plan is priced per currency, and the product chooses the currency and provider

A plan SHALL carry its price as minor units per ISO 4217 currency. A product
SHALL list its prices in the currency its declaration names. A plan with no
price in that currency SHALL NOT be offered, and SHALL be listed in the
operator's admin as unpriced. A provider that does not take the listed
currency SHALL be charged the listed price converted at the operator's rate
for that pair, rounded to the nearest whole unit the provider takes, and a
provider with no rate for the pair SHALL NOT be offered. A converted charge
SHALL record the listed amount, its currency and the rate beside the
charged amount, and every place that shows it SHALL show both, each in its
own currency's format.

#### Scenario: one plan sells in two currencies {#billing/FR-020/S1}
- **WHEN** a plan carries a USD and a RUB price, and two releases name USD/Stripe and RUB/YooKassa
- **THEN** each release offers the plan at its own price through its own provider, and neither shows the other's amount

#### Scenario: a dollar price is charged in dram {#billing/FR-020/S2}
- **WHEN** a release lists Pro at 2000 USD cents, AmeriaBank takes only AMD, the operator's rate is 365 AMD per USD, and a tenant subscribes through AmeriaBank
- **THEN** the charge is for 730000 AMD luma and records 2000, `USD` and the rate 365
- **AND** the checkout and the payment history show "$20" and "7 300 ֏"

#### Scenario: no rate, no provider {#billing/FR-020/S3}
- **WHEN** a release lists in USD, AmeriaBank takes only AMD, and the operator set no USD to AMD rate
- **THEN** AmeriaBank is not offered, and with no other provider the billing section offers no checkout and says payments are not set up

### Requirement: `billing/FR-021` — a provider-owned subscription converts at its period end, without a double charge

A subscription that a provider owns when this change ships SHALL keep its
plan and paid terms until its current period ends. At that moment the
platform SHALL take it over with the payment method the provider holds for
it, and charge the next period itself. Across the conversion, every period
SHALL be charged exactly once and no paid day SHALL be lost. A
subscription whose method cannot be charged off-session SHALL be treated
as a failed payment (`billing/FR-006`), not cancelled.

#### Scenario: the conversion charges each period once {#billing/FR-021/S1}
- **WHEN** a provider-owned monthly subscription reaches its period end after the conversion is scheduled
- **THEN** the provider makes no further charge and the platform charges the next period once, under a key derived from that period
- **AND** the tenant's plan is unchanged throughout

### Requirement: `billing/FR-026` — the platform sells through AmeriaBank, with order numbers it owns

A release whose declaration names AmeriaBank SHALL sell its plans and
credit packs through AmeriaBank at their price in a currency AmeriaBank
takes, converted where the listed currency is not one of them
(`billing/FR-020`). A checkout, a renewal charge and a refund SHALL go
through the payments package's provider interface (`billing/FR-001`), and
the provider's rules SHALL be `design/FR-433`, `design/FR-434`,
`design/FR-435` and `design/FR-446`.

The platform SHALL hand AmeriaBank order numbers from its own table, one
per idempotency key, unique across every tenant. Tenants share the
platform's merchant account, so two tenants with the same number would
share one bank payment. A number once given to a key SHALL stay that key's
number across restarts and retries. A key renumbered because the bank
answered with a payment that names something else SHALL get a number no key
has held, and the number it replaced SHALL never be handed out again.
The table SHALL be written and read only by the platform's billing, never
through a tenant's actor, and its keys SHALL carry no tenant data beyond
the opaque ids already in the idempotency key.

#### Scenario: a tenant subscribes in dram {#billing/FR-026/S1}

- **WHEN** a release lists in USD, AmeriaBank takes AMD at 365 AMD per USD,
  and an owner subscribes to Pro and pays on the bank's page
- **THEN** the bank received 7 300 AMD under a number from the platform's
  table, and the subscription is active once the fetched payment matches
- **AND** a second tenant's checkout in the same minute received a
  different number

### Requirement: `billing/FR-028` — a standing read writes and locks only when something is owed

Reading a tenant's period standing SHALL read its spendable grants once,
and SHALL take the draw's lock and write a draw only when the period's
consumption past the allowance has grown since the last draw. A draw
SHALL still settle exactly what grew, once, under the lock.

#### Scenario: nothing owed writes nothing {#billing/FR-028/S1}
- **WHEN** a tenant holding a grant has used less than its allowance and its standing is read
- **THEN** no credit draw is written and the grant's credits are unchanged

#### Scenario: what grew is drawn once {#billing/FR-028/S2}
- **WHEN** a free tenant holding a 500-credit grant is 7 credits past its allowance and its standing is read twice
- **THEN** the grant has 493 credits left after both reads, and both standings show 493

### Requirement: `billing/FR-027` — the payment provider is called with no transaction open

Starting a subscription's checkout SHALL record its charge and commit
before it asks the provider, and SHALL record the provider's answer after.
Two checkouts of one plan started together SHALL share one charge.

#### Scenario: the provider is asked outside a transaction {#billing/FR-027/S1}
- **WHEN** an unsubscribed tenant starts a checkout of a priced plan
- **THEN** the provider's start runs with no database transaction open, and the charge records the provider's reference

#### Scenario: a repeated checkout reuses its charge {#billing/FR-027/S2}
- **WHEN** a tenant starts a checkout of one plan twice
- **THEN** one pending start charge exists for it

### Requirement: `billing/FR-029` — a subscription through a provider that keeps no cards is prepaid one period at a time

A subscription whose provider keeps no cards SHALL be paid for each period
in advance on the provider's hosted page. Before each period ends, the
platform SHALL open that period's payment as a pay link and tell the
tenant's owners 7 days before the end, 1 day before, and at the end. A
period left unpaid SHALL follow `billing/FR-006`, and at the end of its
grace SHALL return the tenant to the free plan with nothing deleted. An
upgrade SHALL take effect once its prorated amount is paid on the
provider's page, and a downgrade or cancellation SHALL take effect at the
period's end with nothing refunded. Once the provider keeps cards, a
subscription that saved its method at a payment SHALL renew by charging
that method (`billing/FR-003`).

#### Scenario: a prepaid period is renewed by the tenant {#billing/FR-029/S1}
- **WHEN** a Pro subscription through AmeriaBank with saved cards off reaches 7 days before its period ends
- **THEN** a pay link for the next period's amount is open, the owners are told, and nothing is charged
- **AND** when an owner pays through the link, the next period starts at the old period's end

#### Scenario: an unpaid prepaid period ends after its grace {#billing/FR-029/S2}
- **WHEN** a prepaid Pro period ends unpaid and its grace passes
- **THEN** the tenant is on the free plan, its projects are kept, and the billing section offers Pro again

#### Scenario: an upgrade is paid before it applies {#billing/FR-029/S3}
- **WHEN** a prepaid Pro tenant upgrades to Business halfway through the period
- **THEN** the plan stays Pro until the prorated amount is paid on the provider's page, and is Business from then until the same period end

#### Scenario: a saved method renews without a pay link {#billing/FR-029/S4}
- **WHEN** a subscription started through a provider that keeps cards reaches its period end
- **THEN** the saved method is charged and no pay link is opened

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

### Requirement: `billing/FR-031` — an organization sees every payment it made

The billing section SHALL list the organization's payments, newest first: each
subscription charge and credit pack purchase that was paid, refunded or is
waiting, with its date, what it paid for, the listed and charged amounts,
the provider, and its state. A payment waiting on the tenant SHALL carry
its pay link.

#### Scenario: the history lists a period and a pack {#billing/FR-031/S1}
- **WHEN** a tenant paid for a Pro period and a 1,000-credit pack through AmeriaBank
- **THEN** the history shows both, newest first, each with "$" and "֏" amounts, AmeriaBank, and "Paid"

### Requirement: `billing/FR-034` — a product declares its price list

`Lagrange.Billing.seed_plans/0` SHALL seed the file `config :lagrange_billing,
:plans_path` names, as a path or `{app, relative_path}`. No price list SHALL be a
default: `priv/billing/plans.sample.yaml` is a starting point a product copies.
With the key unset it SHALL return an error naming the key and write nothing.

#### Scenario: the declared file is seeded {#billing/FR-034/S1}
- **WHEN** `plans_path` names a product's file
- **THEN** `seed_plans/0` writes that file's plans

#### Scenario: an unset key fails naming it {#billing/FR-034/S2}
- **WHEN** `plans_path` is unset
- **THEN** `seed_plans/0` answers an error naming `plans_path` and no plan is written

### Requirement: `billing/FR-2223` — product-selected listed currency for subscription checkout

A trusted product caller SHALL be able to request a new subscription
checkout in a plan's listed currency. The billing layer SHALL resolve
the amount from the plan, reject an unpriced currency before opening a
hosted checkout, and preserve the release currency for callers that
omit the option.

#### Scenario: a configured provider takes the listed currency {#billing/FR-2223/S1}

- **WHEN** a trusted caller requests a listed plan currency the selected provider takes
- **THEN** the checkout uses that currency and the plan's exact listed amount
- **AND** settlement and renewal keep that listed currency for the resulting subscription

#### Scenario: an existing checkout caller omits the currency {#billing/FR-2223/S2}

- **WHEN** an existing caller requests a plan checkout without a currency
- **THEN** the release currency and the current provider conversion rules still apply

### Requirement: `billing/FR-1957` - the payments package takes rubles through Tochka Bank

The payments package SHALL offer Tochka Bank's internet acquiring as a
provider once its JWT key and customer code are set: a payment link per
order attempt in exact rubles, and an order paid only when the fetched
payment is approved for the order's amount (`billing/FR-001`). An order
in another currency SHALL be refused before anything reaches the bank.
The sandbox's public key SHALL put the provider in test mode against
Tochka's sandbox.

#### Scenario: an order opens a payment link {#billing/FR-1957/S1}
- **GIVEN** Tochka set up with a JWT key, customer code and merchant id
- **WHEN** a shop starts the payment of a 1 234.50 RUB order
- **THEN** Tochka receives the amount 1234.50, the customer code, the merchant id and the order's return address, and the start answers the operation id and the payment link

#### Scenario: an approved payment reads paid for its amount {#billing/FR-1957/S2}
- **WHEN** Tochka reports the operation `APPROVED` for 1234.5
- **THEN** the payment reads succeeded for 123 450 kopecks in RUB and names the order

#### Scenario: a dollar order never reaches the bank {#billing/FR-1957/S3}
- **WHEN** a shop starts the payment of an order in USD through Tochka
- **THEN** the start answers `{:currency, "USD"}` and Tochka receives no call

#### Scenario: the sandbox key is test mode {#billing/FR-1957/S4}
- **WHEN** the JWT key is `sandbox.jwt.token`
- **THEN** the provider is in test mode and calls the sandbox host

### Requirement: `billing/FR-1958` - a Tochka webhook counts only under Tochka's signature

A Tochka webhook SHALL name a payment to fetch only when its JWT verifies
under Tochka's RS256 key and is an `acquiringInternetPayment` of the
merchant's customer code. A webhook that does not verify SHALL change
nothing.

#### Scenario: a signed payment webhook names its operation {#billing/FR-1958/S1}
- **WHEN** a webhook signed by Tochka's key reports `acquiringInternetPayment` for operation `op-1`
- **THEN** the provider names `op-1` for fetching

#### Scenario: a forged webhook changes nothing {#billing/FR-1958/S2}
- **WHEN** a webhook for operation `op-1` is signed by another key
- **THEN** the provider answers unverified and fetches nothing

#### Scenario: a text/plain webhook is read {#billing/FR-1958/S3}
- **WHEN** Tochka posts its JWT as `text/plain`, which no body parser reads
- **THEN** the notification hands the provider the bytes it was sent

### Requirement: `billing/FR-1959` - a refund through Tochka is settled once the bank lists it

A refund through Tochka SHALL send its amount for the payment and SHALL
read settled only once the payment lists that refund.

#### Scenario: a refund settles when listed {#billing/FR-1959/S1}
- **WHEN** a shop refunds 300 RUB of an approved Tochka payment
- **THEN** Tochka receives the amount 3.00, and the refund reads pending until the payment lists it, then succeeded

### Requirement: `billing/FR-1960` - Tochka payments carry a receipt under a VAT type

With a VAT type configured, a Tochka payment SHALL carry a receipt to the
buyer's email with one item per order line at its unit price, and the
checkout SHALL ask for the email.

#### Scenario: a receipt per line {#billing/FR-1960/S1}
- **GIVEN** the VAT type `vat22`
- **WHEN** a shop starts the payment of an order of two lines with the buyer's email
- **THEN** Tochka's receipt endpoint receives the email as the client and two items under `vat22`

### Requirement: `billing/FR-1953` - a grant read with a narrowed select is refunded

A refund of a credit grant SHALL reach the provider that took the payment
with the grant's amount and currency even when the grant was read without
those fields, so an operator's refund from a screen that lists a few fields
never fails.

#### Scenario: a grant read without its provider {#billing/FR-1953/S1}
- **GIVEN** a confirmed credit pack whose grant is read selecting only its id, tenant, credits left and refund time
- **WHEN** the operator refunds that grant
- **THEN** the grant's credits left are zero and the paying provider receives the refund with the payment's reference, amount and currency

### Requirement: `billing/FR-1954` - a fractional dram is refused whatever the currency's case

The AmeriaBank provider SHALL refuse an order priced in fractions of a
dram before anything reaches the bank, whether the order names its
currency as `AMD`, `amd` or not at all.

#### Scenario: a lower-case dram price in fractions {#billing/FR-1954/S1}
- **GIVEN** an order in `amd` whose total is 1050.50 dram
- **WHEN** the shop starts its payment through AmeriaBank
- **THEN** the start answers `amount_not_accepted` and the bank receives no call

### Requirement: `billing/FR-1955` - `lagrange_payments` keeps only the platform's files and takes the provider clients from the open package

`lagrange_payments` SHALL depend on the open provider package and SHALL
hold, besides its aliases, only its application module, `remote_ip.ex`,
its install task, its item declarations and its templates. The provider
clients, the fake provider, the HTTP, money, key, order-number, webhook,
body-reader, renewal, notification, period, proration, clock and config
modules SHALL come from the package.

#### Scenario: the clients come from the package {#billing/FR-1955/S1}
- **WHEN** `LagrangePayments.Providers.Stripe` is called through its alias
- **THEN** the call runs `PaymentProviders.Providers.Stripe` and answers the same as before

#### Scenario: no moved file remains {#billing/FR-1955/S2}
- **WHEN** the files of `packages/lagrange_payments/lib` are listed
- **THEN** each is the application module, `remote_ip.ex`, the install task or an alias of nothing but `defdelegate` lines

### Requirement: `billing/FR-1956` - each moved module keeps a deprecated alias for one window

Each moved public module SHALL keep a `LagrangePayments.*` alias that
delegates every public function and callback to the package's module,
and that is deprecated with the window's end date. A caller SHALL
compile and run unchanged, with a warning naming the replacement.

#### Scenario: a caller compiles with a warning {#billing/FR-1956/S1}
- **WHEN** a module calling `LagrangePayments.Money.new/2` is compiled
- **THEN** it compiles, the warning names `PaymentProviders.Money` and the end date, and the call returns the package's value

#### Scenario: a provider on the old behaviour still compiles {#billing/FR-1956/S2}
- **WHEN** a module with `@behaviour LagrangePayments.Provider` implementing every callback is compiled
- **THEN** it compiles with no missing-callback warning
