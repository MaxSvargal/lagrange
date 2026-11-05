# SCR-001: `webhooks/FR-004/S3` names a provider the framework no longer has

Recommended: accept: remove `webhooks/FR-004` and add `webhooks/FR-006` with S1 and S2 word for word; no code implements S3.

Status: decided
Decision: accepted as proposed (owner, 2026-11-05); see `## Decision`.

## Trigger

Signature: contradiction
Criterion: `webhooks/FR-004/S3`
Iterations affected: 1 (task 2.1)
Cost to date on this criterion: $0.00

## Current text

> #### Scenario: billing's provider is an inbound source {#webhooks/FR-004/S3}
> - **WHEN** billing's Stripe provider is asked for its source key and an event's idempotency key
> - **THEN** it implements the behaviour, its key is `stripe`, and the idempotency key is the provider's event id

## Why the loop cannot satisfy it

Task 2.1 links each webhooks scenario to a test. No test can drive this
one. `lagrange_billing` carries no inbound source: no module there
implements `Lagrange.Webhooks.Inbound`. Stripe lives in
`lagrange_payments` as a payment provider, and billing's notifications
reach it through `LagrangePayments.Notification`, not the inbound
route. A test written for the scenario would have to build the provider
it describes.

The scenario cannot leave on its own: `openspec validate --strict`
refuses a MODIFIED block that drops one scenario, and REMOVED drops the
whole requirement with its two linked scenarios.

## Fault layer

Spec

The requirement's text and S1, S2 still hold and are tested
(`packages/lagrange_kernel/test/lagrange/promoted/deliver_signed_webhooks/inbound_test.exs`).
Only S3 describes code that was removed.

## Proposed replacement

A change REMOVES `webhooks/FR-004` and ADDS `webhooks/FR-006` with the
same requirement text and two scenarios:

> ### Requirement: `webhooks/FR-006` — inbound events are verified, then processed once
>
> (the body of `webhooks/FR-004`, unchanged)
>
> #### Scenario: an event delivered twice is processed once {#webhooks/FR-006/S1}
> - **WHEN** one verified inbound event is received twice and the effects run
> - **THEN** the first receipt is accepted, the second reports a duplicate, and the source handles the event once
>
> #### Scenario: an unverified event is refused {#webhooks/FR-006/S2}
> - **WHEN** an inbound event arrives with a wrong signature
> - **THEN** it is refused as unverified and nothing is recorded or handled

Its citations move with it: the tests' `scenario:` tags, the moduledocs
of `Lagrange.Webhooks.Inbound` and `LagrangeWeb.WebhookController`,
`webhooks/FR-005`'s reference, and `model-access`'s reference at
`openspec/specs/model-access/spec.md`.

## Behavior change?

**NO**

No code implements S3 today, so dropping it changes nothing a caller
sees. S1 and S2 keep their WHEN and THEN word for word under the new
id. A person still decides, since a permanent id is retired.

## Blast radius

contained
Capabilities affected: webhooks, model-access (one reference)

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/webhooks/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [x] tests for `webhooks/FR-004/S1`, `webhooks/FR-004/S2` (retagged to FR-006)

Until it is decided, `webhooks/FR-004/S3` keeps its row in
`ops/baselines/unlinked_scenarios.baseline`.

## Alternatives considered

- Write a Stripe inbound source in `lagrange_billing` so S3 has a
  subject. Rejected: it would bring back the provider mirror the
  framework removed, to satisfy a sentence.
- Keep the row in the baseline for good. Rejected: the dated-row rule
  of `give-every-ratchet-an-owner-and-an-end` would expire it, and a
  scenario nobody can test misleads a reader.
- Reword S3 in a MODIFIED block. Rejected: any S3 that keeps its id
  still needs a subject the framework does not have.

## Decision

Decided 2026-11-05: accepted as proposed (owner, 2026-11-05). Applied to
this change's `specs/webhooks/spec.md`: `webhooks/FR-004` is REMOVED and
`webhooks/FR-006` ADDED with its text and its scenarios S1 and S2 word
for word; `webhooks/FR-005` is MODIFIED to cite `webhooks/FR-006`. The
`model-access` reference moves in `specs/model-access/spec.md`
(`model-access/FR-047`, MODIFIED). The tests' `scenario:` tags, the
moduledocs, the baseline row of `webhooks/FR-004/S3` and the obligation
lock move in the archive commit (task 6.1), since `webhooks/FR-004` is
living until then and retagging earlier would leave its S1 and S2
unlinked. `proposed/contract.yaml` lists `webhooks/FR-006/S1` and `S2`.
