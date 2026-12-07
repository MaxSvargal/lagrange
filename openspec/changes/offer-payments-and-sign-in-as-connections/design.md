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
