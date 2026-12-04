## Why

An operator's refund of a credit pack from the admin console fails since
`charge-and-refund-through-the-paying-provider` (2026-11-28): the console
reads the grant with a narrowed select, so `provider`, `amount` and
`currency` are `Ash.NotLoaded` when the refund effect builds its payload,
and encoding the payload built at
`packages/lagrange_billing/lib/lagrange/billing/credit_grant.ex:58-70` raises. Axonn's
`apps/axonn_admin/test/axonn_admin/credit_grants_screen_test.exs` is red on
the pin of Lagrange 89a6581ec.

## What Changes

- An effect recorded by `Lagrange.Resource.Effects.Changes.Record` loads the
  attributes its record lacks before the outbox entry is built, so every
  effect payload is complete whatever select read the record.

## Consumers

- Axonn admin console: the credit grants screen refunds a grant.
- Every resource with declared effects, through the same change.

Cost: one private function in the record change; one load only when a
selected-out attribute exists.

## Impact

`packages/lagrange_resource/lib/lagrange/resource/effects/changes/record.ex`
and `packages/lagrange_billing/test/lagrange/billing/paying_provider_test.exs`.
