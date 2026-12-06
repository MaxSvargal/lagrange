## ADDED Requirements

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
