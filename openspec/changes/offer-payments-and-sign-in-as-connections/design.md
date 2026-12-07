## Context

`connect-an-organization-to-outside-providers` gave the kernel a
connection resource with a state machine (draft, active, paused,
archived), declared providers per direction, a check before activation,
one default per direction and secrets that no member reads. Its provider
behaviour is shaped for messages: `check/1`, `deliver/2`, `lookup/2`.
Payments and sign-in are not messages: a payment is a `start`, a
callback and a fetch; a sign-in is a redirect and a verification.

## D1. A direction may be used, not only delivered to

A direction declares `use: :call` or `use: :deliver` (the default).
For `:call`, `Lagrange.Integrations.use(scope, direction, fun)` loads the
organization's default active connection of that direction (or a named
one), reveals its credentials into a `Context`, and calls `fun` with the
provider module and the context. Every request the provider makes goes
through `Context.request/3` and is logged masked (`platform/FR-292`). A
failure the provider marks as needing a person pauses the connection
(`platform/FR-293`).

## D2. Features

`features/0` is an optional provider callback answering a list of atoms
and, for payments, `currencies/0`. A need is `%{direction, features,
currency}`. `missing/2` answers `[%{need, offered: [provider]}]` for the
needs no active connection meets, so a product can say "connect Stripe
or Tochka to take payments in rubles" and nothing when all is set.

| Provider | one_time | recurring | refund | receipt | currencies |
|---|---|---|---|---|---|
| Stripe | yes | yes (`charge/3`) | yes | provider-side | many |
| YooKassa | yes | yes (`charge/3`) | yes | yes | RUB |
| Tochka | yes | as its `recurring?/0` answers | yes | yes (`billing/FR-1960`) | RUB |
| Ameriabank | yes | as its `recurring?/0` answers | yes | no | AMD and others |

The table is read from the providers, never written here: a provider's
answer is the only source.

## D3. Callbacks by connection

The inbound route becomes `/_integrations/<direction>/<connection id>`
on the tenant's host. The handler reads the provider from the
connection, lets it verify the callback, and fetches the payment again
with the connection's credentials. A callback for an archived or
unknown connection answers the provider's refused status and logs it.

## Reuse record (Principle XI)

| Need | Looked at | Taken |
|---|---|---|
| Per-tenant credentials, check, default, pause | `Lagrange.Integrations` | The same resource, two more directions |
| Payment calls | `LagrangePayments.Provider` | Unchanged, with credentials from the context |
| Callback trust | `billing/FR-030` re-fetch | The same rule, per connection |

## Forward review

### Related changes

- `connect-an-organization-to-outside-providers`: required; supplies
  `Lagrange.Integrations`, the connection resource and `platform/FR-289`
  to `FR-293`, which this change extends with two directions.
- `sign-visitors-in-through-one-provider-behaviour`: follows; its Google
  and Telegram providers take credentials from a `:sign_in` connection.
- `sell-through-one-order-core`: follows; reads `recurring?/0` through
  `missing/2` and takes payments through `use/3`.
- `slim-lagrange-payments-onto-the-open-provider-package`: parallel; the
  context-credential change to each `LagrangePayments.Provider` carries
  over to the open package.

### Options

Two-way door: the directions, `use/3` and `missing/2` are additive, and a
product that never declares `:payments` or `:sign_in` sees no change.
Rejected: a separate payments-account resource beside connections (D1),
and a table of provider features written in the spec (D2).

### Load and time budget

`use/3` adds one connection read and one secret reveal per payment or
sign-in call, next to a provider round trip that costs far more.
`missing/2` runs when a product draws a screen and reads the
organization's connections once.

### Complexity

`missing/2` is O(needs x providers) over declared providers, a handful
per direction. The callback route is one lookup by connection id.

### Resource bounds

No new process or table. The route `/_integrations/<direction>/<id>`
adds one handler; revealed credentials live in a `Context` for the length
of one call and are never stored.

### Recursion and re-entry

A callback delivered twice re-fetches the payment and finds the same
state, so the second delivery changes nothing (`platform/FR-364/S1`).
`use/3` does not call itself; a provider that needs a second call asks
the context again.

### Failure and degraded mode

A provider failure that needs a person pauses the connection
(`platform/FR-293`) and `missing/2` then lists the need again, so the
product offers reconnecting. A callback for an archived or unknown
connection answers the provider's refused status and is logged. A
provider without `features/0` is treated as meeting nothing, never as an
error.

### Security and tenancy

Credentials are revealed only into the call's `Context` and logged masked
(`platform/FR-292`); a member never reads them. `use/3` loads only the
calling organization's connection (`platform/FR-362/S1`), and a callback
is never trusted: the payment is fetched again with that connection's
credentials (`platform/FR-364/S1`).

### Public interface

New: `Lagrange.Integrations.use/3` and `missing/2`, the directions
`:payments` and `:sign_in`, the `use: :call` direction option, and the
optional provider callbacks `features/0` and `currencies/0`. `deliver/2`
becomes optional; existing `:sms` and mail providers are unchanged.

### Observability

Every request through `Context.request/3` is logged masked as for any
connection. A refused callback and a pause are logged with the connection
id and direction; `missing/2` answers are visible in the product's own
screens.

### Second and third step

Reelsberry's sellers connect their own Stripe or Tochka account through
the same direction; a third direction (storage, maps) declares `use:
:call` and its providers with no kernel change.
