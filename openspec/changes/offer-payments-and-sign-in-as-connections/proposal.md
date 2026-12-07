## Why

An organization connects its own SMS gateway or SMTP server as a
connection (`platform/FR-289` to `FR-293`,
`packages/lagrange_kernel/lib/lagrange/integrations/direction.ex:9`): declared providers, a check
before use, one default per direction, credentials as secrets, a pause
after failures. Its own payment account and its own sign-in providers
have none of that. Payments have one per-tenant provider choice built for
the platform's billing (`billing/FR-030`), and a product that lets its
tenants take money writes its own connection: Axonn keeps a Stripe-only
`Lagrange.Hosting.StripeConnect`
(`packages/lagrange_hosting/lib/lagrange/hosting/stripe_connect.ex:1`) for a
project. A sign-in provider
(a Google OAuth client, a Telegram bot) has no place at all.

The owner asked on 2026-12-07 that payment systems (Stripe, Tochka) and
sign-in providers (Google, Telegram) be platform capabilities that
products and the sites they host offer to their owners, and that a
product can tell what a feature still lacks so it can offer the
connection in its own screens.

## What Changes

- **Two directions, `:payments` and `:sign_in`.** A product declares the
  providers it offers for each, as it does for `:sms`. A payments
  provider is a `LagrangePayments.Provider` (Stripe, Tochka, YooKassa,
  Ameriabank) whose credentials come from the connection, not from the
  release's environment. A sign-in provider is a provider of
  `sign-visitors-in-through-one-provider-behaviour` (mail link, Google,
  Telegram).
- **Features per provider.** A provider states what it can do:
  `one_time`, `recurring`, `refund`, `receipt` and its currencies for
  payments; `verified_email` for sign-in. A connection's check proves the
  credentials before it is active (`platform/FR-290`).
- **Use without delivery.** `deliver/2` becomes optional: a direction
  whose providers are called directly (payments, sign-in) gets the
  connection's context with revealed credentials through
  `Lagrange.Integrations.use/3`, logged masked as every call is.
- **What a need lacks.** `Lagrange.Integrations.missing/2` takes an
  organization and a list of needs (a direction, its features, a
  currency) and answers, for each need no active connection meets, the
  declared providers that would meet it. A product shows that answer in
  its own screens (Axonn: a banner in the chat).
- **Callbacks find their connection.** A provider's inbound callback is
  routed by the connection's id in its path, and the payment is fetched
  again with that connection's credentials (`billing/FR-030`'s rule that
  a callback is never trusted).
- **Axonn's StripeConnect becomes a connection.** `studio/FR-327`'s
  account moves to a `:payments` connection in Axonn's own change.

## Non-Goals

- The platform's own billing keeps its provider choice (`billing/FR-030`)
  for what tenants pay the platform. A connection is the tenant's money.
- Screens. Each product draws its own connect flow; the platform offers
  the resource, the check and `missing/2`.
- A shared OAuth client run by the platform for managed hosts:
  `sign-visitors-in-through-one-provider-behaviour`, version 2.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: the `:payments` and `:sign_in` directions, provider
  features, use without delivery, and `missing/2`.

## Impact

- `packages/lagrange_kernel`: `Lagrange.Integrations` (directions,
  `use/3`, `missing/2`), the provider behaviour's optional `deliver/2`,
  and the callback route by connection.
- `packages/lagrange_payments`: each provider takes its credentials from
  a context, as the open package `payment_providers` already plans.
- Axonn: `Axonn.Studio.Connected` and `Lagrange.Hosting.StripeConnect`'s
  caller move to the connection, in Axonn's own change.

## Consumers

- Axonn: `apps/axonn/lib/axonn/studio/connected.ex` (a project's Stripe
  account today; sites' checkout and sign-in next).

Generic: Reelsberry's sellers would connect their own Stripe or Tochka
account and a product would ask `missing/2` before showing "Buy" the same
way; the resource names no product concept and the policy (what to offer,
where to show it) stays in the product.
Cost: two directions, `use/3`, `missing/2`, one route; `deliver/2`
becomes optional.
Escape hatch: a product may call a `LagrangePayments.Provider` with its
own credentials, as it does today.
