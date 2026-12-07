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

- `connect-an-organization-to-outside-providers` (archived): extends its
  connection resource with two directions.
- `sign-visitors-in-through-one-provider-behaviour`: its providers are
  the `:sign_in` direction's providers.
- `sell-through-one-order-core`: calls payments through a `:payments`
  connection.
- `slim-lagrange-payments-onto-the-open-provider-package`: depends on
  it; the providers take credentials from a context.
- `take-payments-through-tochka`, `find-a-billing-provider-through-one-function`:
  independent; they change the platform's own billing, which keeps its
  provider choice (`billing/FR-030`).

### Options

One-way door: the callback path `/_integrations/<direction>/<connection id>`
is registered at each provider by the tenant, and `use/3` and
`missing/2` are a public interface products call.

Criteria, in order: a tenant's credentials stay per organization and
masked; a product asks one function what is missing; callbacks are
never trusted; reuse of what exists.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Two more directions on `Lagrange.Integrations` | `use/3`, `missing/2`, one route | one provider module per new provider | the message-shaped behaviour grows optional callbacks | ~400 |
| A connection resource per product (Axonn's `StripeConnect` shape) | none in Lagrange | every product writes check, secrets, pause again | drift and a weaker copy of the secrets rule | ~600 per product |
| Extend billing's per-tenant provider choice (`billing/FR-030`) | small | tenants' money mixes with what tenants pay the platform | wrong charge | ~250 |
| Chosen: two more directions on `Lagrange.Integrations` | | | | |

Switch if: a third direction needs a callback shape `use/3` and the
route cannot carry.

### Load and time budget

`use/3` adds one read of the default connection and one secret reveal
per provider call, beside a provider round trip of hundreds of
milliseconds. `missing/2` reads the organization's active connections
once per call. No measured baseline: none of it is built.

### Complexity

O(connections of one organization) per `use/3` and `missing/2`; an
organization has a handful.

### Resource bounds

No process of its own; each provider call is one HTTP request through
`Context.request/3`, bounded by the provider client's timeout.

### Recursion and re-entry

A provider retrying a callback re-enters the handler; the payment is
fetched again, so a repeat reads the same state; the consumer's
transition (the order core's idempotency key) makes it change nothing.
The handler starts no further callback.

### Failure and degraded mode

A connection that fails its check never becomes active, and `missing/2`
then names the provider to connect. A failure marked as needing a
person pauses the connection (`platform/FR-293`) and the product shows
the need again. A callback for an archived or unknown connection is
refused and logged. Other directions and the platform's own billing
keep working.

### Security and tenancy

Credentials are secrets no member reads, revealed only into the
`Context` of one call and logged masked (`platform/FR-292`). `use/3`
reads only the scope's organization (`platform/FR-362/S1`). A callback is
never trusted: the payment is fetched with that connection's
credentials (`platform/FR-364/S1`).

### Public interface

New: the `:payments` and `:sign_in` directions, `use: :call`,
`Lagrange.Integrations.use/3`, `missing/2`, the optional `features/0` and
`currencies/0` callbacks, and the callback route by connection.
Compatible: `deliver/2` becomes optional, so existing message providers
are unchanged, and `LagrangePayments.Provider` keeps the release
environment as its default.

### Observability

Every provider call is in the connection's masked call log; a paused
connection and a refused callback are logged with the connection's id.

### Second and third step

Axonn moves `StripeConnect` to a `:payments` connection and shows
`missing/2` in its chat; the order core takes payment through it. At 10x
providers, `features/0` stays the only source of the feature table, so
the table never grows by hand.

### Grounding

`packages/lagrange_kernel/lib/lagrange/integrations/direction.ex:9`,
`packages/lagrange_hosting/lib/lagrange/hosting/stripe_connect.ex:1`.
