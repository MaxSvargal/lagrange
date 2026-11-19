# SCR-001: `lookup/2` takes an external id that a lost reply never returned

Status: accepted

Recommended: accept; `lookup/2` takes a `%Lagrange.Integrations.Sent{reference, external_id}`, and `Context` carries a stable `reference` per message that providers send as their client message id.

<!-- Written by the agent drafting deliver-outbound-messages-with-receipts. -->

## Trigger

Signature: contradiction
Criterion: design D4 and the `Public interface` block of
`connect-an-organization-to-outside-providers` (the optional
`Provider.lookup/2` and `Lagrange.Integrations.Context`)
Iterations affected: none; found while drafting
`deliver-outbound-messages-with-receipts` (`platform/FR-298`)
Cost to date on this criterion: $0.00

## Current text

> `@callback lookup(Lagrange.Integrations.Context.t(), external_id :: String.t()) ::
> {:ok, Lagrange.Integrations.Receipt.t()} | {:error, Lagrange.Integrations.Failure.t()}`

> `Lagrange.Integrations.Context`: `tenant_id`, `connection_id`,
> `provider`, `settings`, `secrets` (the revealed credentials map), and
> `Context.request(ctx, operation, req_opts)`

## Why the loop cannot satisfy it

The design gives `lookup/2` for asking a provider what became of a message,
and nothing in this change calls it. Its first caller,
`deliver-outbound-messages-with-receipts`, needs it in two places: polling an
accepted message (the external id is known) and recovering after a lost
reply (the provider accepted, the answer never arrived, so the external id is
not known). The second is the case that prevents a second SMS
(`platform/FR-298/S1`). With only an external id as the argument, the lost
reply case cannot be asked at all, and no field of `Context` names the
message to the provider.

## Fault layer

Plan

The callback and the context are fixed in this change's design, not in its
specs or contract; the code is not built. Fixing it in the dependent change
would leave a published callback that the first caller cannot use.

## Proposed replacement

> `@callback lookup(Lagrange.Integrations.Context.t(), Lagrange.Integrations.Sent.t()) ::
> {:ok, Lagrange.Integrations.Receipt.t()} | :unknown | {:error, Lagrange.Integrations.Failure.t()}`
> where `%Lagrange.Integrations.Sent{reference: String.t(), external_id: String.t() | nil, accepted_at: DateTime.t() | nil}`;
> `:unknown` means the provider has no record of the reference.

> `Lagrange.Integrations.Context`: `tenant_id`, `connection_id`,
> `provider`, `settings`, `secrets`, `reference` (a stable client id for
> the message, the same on every attempt, or nil for `check/1`), and
> `Context.request(ctx, operation, req_opts)`. A provider that can SHOULD
> send `reference` to its service as the client message id.

## Behavior change?

**NO**

Nothing in this change calls `lookup/2`, and no scenario of
`platform/FR-289` to `FR-295` reads it or the context's fields; the
deliveries, checks, pauses and logs of every scenario are the same under
both texts. The change is to an optional callback's argument and an
additive context field, before either is built.

## Blast radius

contained
Capabilities affected: platform

## Downstream regeneration required

- [x] design.md: D4 gains `reference` in `Context`; the `Public interface`
  block takes the replacement `lookup/2` and `Sent`
- [x] proposal.md: line 25 names `lookup/2` over the sent message
- [x] proposal.md and design.md: name the later SMTP change in full,
  `send-organization-mail-through-its-own-smtp-connection` (proposal line
  44, design lines 177 and 350)
- [x] tasks.md: task 1.1 adds `Sent` and `Context.reference` beside
  `Context`, `Receipt` and `Failure`
- [x] tests for none: no scenario changes

## Alternatives considered

- Keep `lookup(ctx, external_id)` and add `lookup_by_reference/2`.
  Rejected: two callbacks for one question, and a provider that implements
  only the first still cannot help after a lost reply.
- Make the dependent change amend the callback when it is built.
  Rejected: the callback would be published and adapters written against
  it (RESHER's SMS provider) before the amendment.

## Decision

By:
Date:
Rationale:

## Decision

By: person (owner, standing permission 13)
Date: 2026-11-19
Rationale: accepted as recommended; after a lost reply only the stable reference identifies the message, so lookup takes the Sent record and Context carries the reference.
