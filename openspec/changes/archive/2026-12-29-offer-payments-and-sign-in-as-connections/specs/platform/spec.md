## ADDED Requirements

### Requirement: `platform/FR-362` - payments and sign-in providers are connections of their organization

The kernel SHALL declare the directions `:payments` and `:sign_in`, used
by call. A product SHALL declare the providers it offers for each, and an
organization SHALL connect them under `platform/FR-289` to
`platform/FR-293`: a check before activation, one default per direction,
credentials no member reads. `Lagrange.Integrations.use/3` SHALL hand a
provider the context of the organization's connection, and every call it
makes SHALL be logged masked.

#### Scenario: a payment starts with the organization's own keys {#platform/FR-362/S1}
- **GIVEN** organization O with an active `:payments` connection to the fake provider holding key "sk-o"
- **WHEN** a payment is started through `use(O, :payments, fun)`
- **THEN** the provider receives "sk-o", the exchange log holds the call with "sk-o" masked, and organization P's connection is never read

#### Scenario: an unchecked payments connection is not used {#platform/FR-362/S2}
- **WHEN** an owner creates a `:payments` connection whose check answers "invalid key" and a payment is asked through it
- **THEN** the connection stays a draft and the payment is refused as "no connection"

### Requirement: `platform/FR-363` - a product learns what a need lacks and which providers would meet it

`Lagrange.Integrations.missing/2` SHALL answer, for each need (a
direction, features and an optional currency) that no active connection
of the organization meets, the declared providers whose stated features
and currencies meet it, and nothing for a need already met. A stub
provider SHALL NOT be offered in production (`platform/FR-289`).

#### Scenario: rubles need a ruble provider {#platform/FR-363/S1}
- **GIVEN** a product declaring Stripe and Tochka for `:payments`, and an organization with no payments connection
- **WHEN** `missing/2` is asked for `%{direction: :payments, features: [:one_time], currency: "RUB"}`
- **THEN** it answers that need with the providers whose currencies include RUB

#### Scenario: a met need answers nothing {#platform/FR-363/S2}
- **WHEN** the organization activates a connection meeting the need and asks again
- **THEN** `missing/2` answers an empty list

#### Scenario: a recurring need skips one-time providers {#platform/FR-363/S3}
- **WHEN** a need asks for `[:recurring]` and the organization's only connection is to a provider without it
- **THEN** the need is answered with the declared providers that state `:recurring`

### Requirement: `platform/FR-364` - a provider's callback is read through its connection and never trusted

An inbound callback SHALL be routed by the connection id in its path. The
provider SHALL verify it with that connection's credentials, and the
payment SHALL be fetched again through the same connection before any
state changes. A callback for an unknown, archived or other
organization's connection SHALL change nothing and SHALL be answered with
the provider's refused status.

#### Scenario: a forged paid callback changes nothing {#platform/FR-364/S1}
- **WHEN** a callback claims payment "p1" paid and the fetch through the connection answers it pending
- **THEN** nothing is marked paid and the fetch is logged

#### Scenario: a callback names another organization's connection {#platform/FR-364/S2}
- **WHEN** a callback on organization O's host names organization P's connection
- **THEN** it is refused as unknown and nothing of P is read
