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

Subscriptions, renewal and plan change are not here: the platform owns
them in `own-subscriptions-through-payments`.

No billing record, action or screen SHALL name a provider-specific concept
outside the provider's implementation and the per-provider references it
stores. A provider's own ids SHALL be stored as references keyed by
provider.

#### Scenario: a second provider needs no domain change {#billing/FR-001/S1}

- **WHEN** a test provider implementing the interface is configured in place of the first provider
- **THEN** checkout that saves a method, notification processing, a charge of the saved method, reading a payment and refund all work against it without any other change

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

The platform SHALL NOT collect, store or display card numbers or bank details. Starting a subscription and changing payment details SHALL send the tenant to the provider's hosted checkout or billing portal and bring them back to studio settings. A tenant who completes checkout and returns before the provider's event arrives SHALL see the change as pending, not failed. A tenant who leaves checkout without paying SHALL be brought back to studio settings showing the plan they had and the way to upgrade, with no pending notice, and reloading that page SHALL show the same.

#### Scenario: returning from checkout before the webhook {#billing/FR-005/S1}

- **WHEN** a tenant completes checkout and returns to studio settings before the provider's event is applied
- **THEN** the billing section shows the upgrade as pending

#### Scenario: leaving checkout without paying {#billing/FR-005/S2}

- **WHEN** a tenant on a free plan leaves the provider's checkout without paying and lands back in studio settings
- **THEN** the billing section shows the free plan and the way to upgrade, with no pending notice, and after a reload shows the same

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

#### Scenario: seeding twice leaves the four plans once {#billing/FR-008/S1}

- **WHEN** the builder's price list is seeded twice
- **THEN** there is one row for each of Free, Pro, Business and Enterprise
- **AND** each carries the seed file's prices, allowance and features

#### Scenario: Enterprise has no list price {#billing/FR-008/S2}

- **WHEN** the builder's price list is seeded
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

### Requirement: `billing/FR-013` — events of one second are settled by the provider's current state, not by arrival order

A provider event is stamped with the provider's time in whole seconds. When an event of a subscription carries the same time as the state already applied and names a different state, the platform SHALL NOT keep whichever arrived first and discard the other. It SHALL read the subscription's current state from the provider and apply that, and the mirror and the tenant's derived plan SHALL then show it. An event strictly older than the applied state SHALL still change nothing and SHALL NOT cause a call to the provider. An event of the same time that names the state already applied SHALL change nothing.

When the provider's state cannot be read, the event SHALL be left failed and retried (`billing/FR-002`), and the mirror SHALL keep its state until a read succeeds. A tie SHALL NOT be settled by a guess.

#### Scenario: a payment that arrives as two events of one second ends active {#billing/FR-013/S1}

- **WHEN** a subscription's `incomplete` event and its `active` event carry the same second, in either arrival order, and the provider's current state is `active`
- **THEN** the mirror is `active` and the tenant has the paid plan

#### Scenario: a cancellation that ties with an earlier event is not lost {#billing/FR-013/S2}

- **WHEN** an `active` event and a `canceled` event carry the same second, `canceled` arrives second, and the provider's current state is `canceled`
- **THEN** the mirror is `canceled` and the tenant's plan no longer carries paid terms

#### Scenario: an older event neither changes the mirror nor reaches the provider {#billing/FR-013/S3}

- **WHEN** an event with an earlier time than the applied state arrives
- **THEN** the mirror is unchanged and the provider receives no request for it

#### Scenario: an unreadable provider leaves the event for a retry {#billing/FR-013/S4}

- **WHEN** a tie is found and the provider's answer is an error
- **THEN** the event is failed and retried, the mirror is unchanged, and the next successful retry settles it

#### Scenario: a repeated state of one second changes nothing {#billing/FR-013/S5}

- **WHEN** an event of the applied second names the state already applied
- **THEN** the mirror is unchanged and the provider receives no request for it

### Requirement: `billing/FR-014` — a plan change moves the fixed price and the overage price together

When the platform asks the provider to change a subscription's plan, the request SHALL move every priced item of the subscription to the target plan's prices: the plan's fixed price and its overage price. The request SHALL be one request to the provider, so a subscription is never left with the new plan's fixed price and the old plan's overage price.

A target plan with no overage price SHALL leave the subscription with no overage item. A target plan with an overage price SHALL give a subscription that had none one. A plan with no fixed price at the provider SHALL be refused before any request is made (`billing/FR-003`).

#### Scenario: both prices move {#billing/FR-014/S1}

- **WHEN** an operator moves a subscription that has a fixed item and an overage item to a plan with a different fixed price and a different overage price
- **THEN** the provider receives one request that sets the fixed item to the new fixed price and the overage item to the new overage price

#### Scenario: a plan without an overage price drops the overage item {#billing/FR-014/S2}

- **WHEN** a subscription with an overage item is moved to a plan that has no overage price
- **THEN** the request removes the overage item and sets the fixed price

#### Scenario: a plan with an overage price adds it {#billing/FR-014/S3}

- **WHEN** a subscription with only a fixed item is moved to a plan that has an overage price
- **THEN** the request sets the fixed price and adds an overage item at the plan's overage price

#### Scenario: a plan with no price at the provider is refused first {#billing/FR-014/S4}

- **WHEN** an operator moves a subscription to a plan that has no fixed price at the provider
- **THEN** the request is refused with the plan named, and the provider receives nothing

### Requirement: `billing/FR-015` — a period's usage stays in its own period, whenever the renewal is applied

The tokens counted for a subscription's current period SHALL be those recorded in the half-open range from the period's start to its end (`metering/FR-023`), never beyond the end, whether or not the provider's renewal has been applied. Consumption after the end SHALL count toward the next period against that period's allowance, exactly once.

Platform-funded consumption of a period that was not reported before the period closed SHALL be recorded once as an accounting gap that names the tenant, the period and the tokens, and SHALL NOT be reported to the provider (`billing/FR-004`). This holds when the renewal was applied after the end and when it was applied before the reporter's next run. Running the reporter again SHALL record nothing further for the same period.

#### Scenario: tokens after the end are not the old period's overage {#billing/FR-015/S1}

- **WHEN** the reporter runs after a period's end and before the renewal is applied, and the tenant consumed tokens after that end
- **THEN** nothing of those tokens is reported for the old period

#### Scenario: they count once in the new period {#billing/FR-015/S2}

- **WHEN** the renewal is then applied and the reporter runs again
- **THEN** those tokens are counted in the new period against the new period's allowance, and reported only as far as they exceed it

#### Scenario: an unreported tail is a gap, once {#billing/FR-015/S3}

- **WHEN** the renewal is applied before the reporter's next run and the tenant had unreported platform-funded tokens in the old period beyond its allowance
- **THEN** one accounting gap names the old period and those tokens, nothing is sent to the provider for them, and a second run records no second gap

#### Scenario: a period still open is reported as before {#billing/FR-015/S4}

- **WHEN** the reporter runs inside a period
- **THEN** the overage so far is reported, incrementally and once, as `billing/FR-004` requires

### Requirement: `billing/FR-016` — an organization has at most one live subscription and one open checkout

The platform SHALL NOT open a checkout for an organization that holds a subscription at the provider in a live state (active, past due, trialing, or awaiting its first payment). The person who asked SHALL be told the organization already has a subscription and be given the way to the provider's billing portal, where a plan is changed. Nothing SHALL be created at the provider for the refused request.

Opening a checkout for an organization that already has an unfinished checkout SHALL give the person that same checkout when it is for the same plan, and SHALL end the earlier checkout and open a new one when it is for another plan. Two requests at once SHALL NOT yield two open checkouts.

#### Scenario: a subscribed organization is not sent to pay again {#billing/FR-016/S1}

- **WHEN** a member presses Upgrade for an organization that has an active subscription (from a page opened before it was paid)
- **THEN** no checkout is created at the provider, and the member is told the organization already has a subscription and shown the portal link

#### Scenario: the same plan reuses the open checkout {#billing/FR-016/S2}

- **WHEN** a second member presses Upgrade for the plan whose checkout the organization already has open
- **THEN** the second member is sent to that same checkout and no second one is created

#### Scenario: another plan replaces the open checkout {#billing/FR-016/S3}

- **WHEN** a member presses Upgrade for a different plan while the organization has a checkout open for another
- **THEN** the earlier checkout is ended at the provider and a new one is opened for the chosen plan

#### Scenario: two presses at once open one checkout {#billing/FR-016/S4}

- **WHEN** two members press Upgrade for the same plan at the same moment
- **THEN** the provider holds one open checkout for the organization afterwards, and both members are sent to it

### Requirement: `billing/FR-017` — a provider event for an organization that no longer exists is ignored

A subscription event whose billing customer belongs to an organization that has been finalized SHALL be settled as ignored, with the organization named in the event's outcome. It SHALL NOT be applied to the subscription mirror, SHALL NOT derive a plan for the missing organization, and SHALL NOT be retried.

#### Scenario: an event after finalizing changes nothing {#billing/FR-017/S1}

- **WHEN** a verified subscription event arrives for the customer of an organization that was finalized
- **THEN** it is stored, settled as ignored, and the subscription rows are unchanged

### Requirement: `billing/FR-018` — the last period of a canceled subscription is closed out like any ended period

The usage of the last period of a subscription the provider has canceled SHALL be closed out as `billing/FR-015` closes out an ended period. The period is taken from its start to the earlier of its end and the moment of the cancellation. Platform-funded tokens in it above the plan's allowance that no report covered SHALL be recorded once as an accounting gap that names the tenant, the period and the tokens, and SHALL NOT be reported to the provider. Platform-funded consumption of that period that was recorded after the period ended SHALL be recorded once as an accounting gap, as for a renewed period. Running the reporter again SHALL record nothing further for the same period.

Why: the reporter walked only subscriptions that were active or past due, so a canceled subscription's unreported tail left no report and no gap, and the platform could not say what it had not billed.

#### Scenario: a canceled subscription's unreported tail is a gap, once {#billing/FR-018/S1}

- **WHEN** the provider has canceled a subscription and the tenant had unreported platform-funded tokens in its last period beyond the plan's allowance
- **THEN** one accounting gap names that period and those tokens, nothing is sent to the provider for them, and a second run records no second gap

#### Scenario: consumption recorded after the cancellation is a gap too {#billing/FR-018/S2}

- **WHEN** platform-funded consumption of that last period is recorded after the cancellation
- **THEN** it is recorded once as an accounting gap and nothing is sent to the provider for it

#### Scenario: what was reported before the cancellation is not recorded again {#billing/FR-018/S3}

- **WHEN** the tokens above the allowance were all reported before the subscription was canceled
- **THEN** the reporter records no gap for the period and sends nothing

#### Scenario: consumption after the cancellation is not the canceled period's {#billing/FR-018/S4}

- **WHEN** a subscription is canceled before its period's end and the tenant then consumes platform-funded tokens
- **THEN** those tokens are not counted in the canceled period and no gap is recorded for them

### Requirement: `billing/FR-019` — a usage report the provider's duplicate window has passed is never resent

An unsent usage report SHALL be resent unchanged only while its period is open and the provider can still recognise its idempotency key as a repeat, which is 24 hours from when the report was written. A report that is older than that, or whose period has ended, and is still not confirmed sent SHALL NOT be resent. It SHALL be recorded once as an accounting gap that names the tenant, the period, the tokens and the report's key, and its tokens SHALL stay counted as covered, so a later report for the same period carries only what came after. Reports inside the window are resent as before.

Why: after the window the provider no longer deduplicates the key, so a resend of a report the provider had already taken bills the same tokens twice. A double charge is a wrong charge; a gap that records the unconfirmed report lets the operator settle it against the provider.

#### Scenario: a report inside the window is resent under its key {#billing/FR-019/S1}

- **WHEN** a usage report written less than 24 hours ago is not confirmed sent and the reporter runs
- **THEN** it is sent again unchanged under the same key, and no gap is recorded

#### Scenario: a report past the window is a gap and is not resent {#billing/FR-019/S2}

- **WHEN** a usage report written more than 24 hours ago is not confirmed sent and the reporter runs
- **THEN** nothing is sent for it and one accounting gap names it, and a second run records no second gap

#### Scenario: later usage is reported without the stale tokens {#billing/FR-019/S3}

- **WHEN** a tenant consumes more after its stale report was recorded as a gap, inside the same open period
- **THEN** the next report carries only the tokens consumed since, so no token is reported twice

#### Scenario: a report of an ended period is a gap at any age {#billing/FR-019/S4}

- **WHEN** a usage report written less than 24 hours ago is not confirmed sent and its period has ended
- **THEN** nothing is sent for it and one accounting gap names it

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
SHALL sell in the currency and through the provider its declaration names.
A plan with no price in that currency SHALL NOT be offered, and SHALL be
listed in the operator's admin as unpriced. Amounts SHALL be shown in the
currency's own format and never converted.

#### Scenario: one plan sells in two currencies {#billing/FR-020/S1}
- **WHEN** a plan carries a USD and a RUB price, and two releases name USD/Stripe and RUB/YooKassa
- **THEN** each release offers the plan at its own price through its own provider, and neither shows the other's amount
