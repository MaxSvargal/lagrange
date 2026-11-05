## Context

Requirements, scenarios, KB, unlinked: testing 115/344/150/183, verification 91/209/102/108, platform 70/196/103/108, model-access 56/141/92/108, accounts 55/148/89/123, deployment 46/130/66/66, admin-console 41/77/49/55, engine 30/92/52/81, tenancy 28/80/36/43, billing 24/47/29/47, metering 21/52/32/51, assets 21/45/30/39, operators 20/58/33/43, observability 11/18/13/12, hosting-routing 10/21/13/0, web-shell 9/27/14/15, hosting 6/21/11/0, webhooks 5/14/7/14, agents 1/2/1/0. Total 660, 1,722, 921KB. `bytes.ceiling` reports only and blocks only on a row naming no living spec (`spec_bytes.ex:1-6,15,32-41`). No capability freeze mechanism exists, and `obligations.lock` is the nearest.

## Goals / Non-Goals

**Goals:** a new person can learn what the engine promises from its spec.

**Non-Goals:** more bytes overall. Trimming testing pays for some of the growth.

## Decisions

### D1. Freeze counts, not edits

`freeze:` rows in `openspec/config.yaml` name capabilities. `gatehouse_openspec` compares added and removed in the delta. Modifying a requirement stays free. Rejected: human review only, since that is the written rule that already failed.

The freeze waits until in-flight changes that add testing ids land or carry reasons. This change set adds ten to `testing` and five to `verification`, so it applies only after them.

### D2. Bytes report against a real row

`--write` once sets each flagged spec's row to its size today, rounded up. Then an overage is a `warned` finding a reviewer reads, and lowering a row is a task. Growth of `testing` and `verification` is held by the freeze (D1), which counts requirements and blocks. Rejected: blocking on bytes, because `testing/FR-059` keeps every ceiling report-only, and the owner kept that rule on 2026-11-04 with one exception, an expired debt row. Rejected: blocking at today's arbitrary numbers, since 13 specs would fail on day one and nobody would learn anything.

### D3. Where new requirements come from

For engine, web shell and hosting, a task reads the public surface from `state-the-public-surface` and writes residue only: the behaviour an Ash declaration cannot state. Ids come from `mix openspec.id.next`, and each task lands as its own small change. Lib lines per requirement is the signal, not the target, since a count target invites filler.

### D4. Enforcement

| Rule | Mechanism |
|---|---|
| Frozen stays frozen | `mix openspec.check` |
| Bytes are read | `spec_bytes` step ending `warned` (D2) |
| New requirements are real | Each scenario links to a test, with `testing/FR-016` holding the baseline |

### D5. A retired scenario leaves by a new id (SCR-001, owner, 2026-11-05)

`webhooks/FR-004` is REMOVED and its text and scenarios S1 and S2 return
word for word as `webhooks/FR-006`; `webhooks/FR-005` and
`model-access/FR-047` cite the new id. The tests are rekeyed, the
moduledocs recited and the `webhooks/FR-004/S3` baseline row dropped in
the archive commit (task 6.1), because `webhooks/FR-004` is living until
then: rekeying earlier would leave its S1 and S2 unlinked.

### D6. A replaced checkout is ended at the provider, and a late payment is refunded (SCR-002, owner, 2026-11-05)

Both halves: `LagrangePayments.Provider` gains an optional `cancel/1`
(Stripe expires the Checkout Session, AmeriaBank and YooKassa cancel the
order, a provider without it keeps the local abandon), and a payment that
still reaches an abandoned checkout is refunded and starts nothing. The
refund half is what holds the money promise: a provider may refuse to
cancel an order (already paid, already expired, a state its API does not
cancel from), so `cancel/1` answers `{:error, reason}`, the platform logs
it, and the new checkout opens anyway. Refusing the person's new
checkout over a provider's refusal would harm them for a defect the
refund already repairs. `cancel/1` runs after the checkout lock is
released, as every provider call does (`billing/FR-027`). The refund
reuses the already-subscribed path of `Subscriptions.start/2`, keyed
`refund-<charge id>` so a notification delivered twice refunds once.
Alternatives: A alone (rejected by the owner: a provider without
`cancel/1`, or one that refuses, leaves the paid-abandoned path starting
the earlier plan); B alone (rejected by the owner: the provider's page
stays payable when it need not).

Blast radius: critical. A refund the platform did not issue before, and
three providers' calls, are money semantics, so re-approval is the
person's.

### D7. Plan choices are a framework answer (SCR-003, owner, 2026-11-05)

`Lagrange.Billing.plan_choices/1` gives a tenant every plan of the price
list in order, each marked `:current`, `:upgrade`, `:downgrade` or
`:contact`; a product's settings page draws it. Upgrade and downgrade
are by price in the release's currency against the tenant's plan, and a
plan sold by contact is `:contact` whatever its place. It reuses
`upgrade_plans/1`'s currency filter and `sold_by_contact?/1`.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.Openspec` check pipeline | Extended with the freeze pass. |
| `spec_bytes.ex` | Extended to end `warned` on an overage or a missing row (D2). |
| `obligations.lock` | Considered for the freeze, rejected because it locks text, not count. |
| `openspec.scenario.skeleton` | Adopted for linking billing and webhooks. |
| `mix openspec.id.next` | Adopted for ids. |

### Implementation notes

- 1.1: rows round up to the next 1,000 bytes, through `mix gatehouse.openspec.bytes --reset`. `--write` still only lowers. The step already ended `warned` through `Gatehouse.Gates.check!/2`; the mix task now returns `{:warned, text}` too. The tests live in `gatehouse_openspec`, where `spec_bytes.ex` is, not in `gatehouse` as `contract.yaml` names.
- 1.2: the freeze list is a `freeze:` key of the `openspec:` section in `.gatehouse.exs`, where every other check setting lives, not `openspec/config.yaml`. A delta states its reason with a line `Freeze reason: <text>` in the capability's delta `spec.md`. A passing reason prints as an advisory finding, so the step reads `warned` and a reviewer sees it.
- 2.1: twelve webhooks scenarios link by turning their tests' `subject:` tags into `scenario:` tags. `webhooks/FR-005/S1` links through a second fixture product, declared in its test, posting through the kit's `/webhooks/:source` route with the kit's `RawBody` reader. `webhooks/FR-004/S3` has no possible test: billing no longer carries a Stripe provider, no module in `lagrange_billing` implements `Lagrange.Webhooks.Inbound`, and Stripe lives in `lagrange_payments` as a payment provider, not an inbound source. `openspec validate --strict` refuses a MODIFIED block that drops a scenario, and REMOVED drops whole requirements, so dropping it needs a REMOVED-plus-ADDED rewrite of `webhooks/FR-004` as `webhooks/FR-006`. That is a permanent id retired, so it goes to the owner as SCR-001; its baseline row stays until then.

- 2.2: 25 of 47 billing scenarios link. Four existing tests in `lagrange_payments` and `lagrange_billing` take `scenario:` tags; the rest are new tests in `lagrange_billing/test/lagrange/billing/checkout_test.exs` and `seed_plans_test.exs`, plus two in `lagrange_payments`. Billing tests drive a provider written in the test and set by `with_config`, never the SDK's Fake: the Fake reads node app env, and `Ops.TestPutEnv` forbids writing that from a package that reads `Lagrange.Config`. Where a THEN names a product screen (the billing section, studio settings), the link covers the framework answer that screen draws: `Subscriptions.pending?/1`, `Billing.enabled?/0`, `upgrade_plans/1`, `{:error, :already_subscribed}`. `billing/FR-016/S3` needs a provider cancel no provider has (SCR-002); `billing/FR-009/S2` is a product page with no framework answer (SCR-003). The other 20 need longer fixtures (renewal, overage, credit packs, prepaid periods, conversion, AmeriaBank) and move to task 2.3, so 2.2 closes on what one session could test. `LagrangePayments.Stripe` now reads its key through the package's `Config.get_env/2`, as AmeriaBank already did, so the `billing/FR-012/S1` test sets a pasted publishable key with `with_config` instead of writing node app env. The new tests raise the billing test tree's `lines` and `sync` counts past `test.ceiling`; the gate reports that and does not block, and a later split lowers it.
- 6.x: `proposed/contract.yaml` carries the four testing rows with `testing/FR-932`'s test at its real place in `gatehouse_openspec` (1.1), and the rows the owner's answers add.
- 3.1 and 3.2: a module counts as residue when it cites no requirement of its own capability (`engine`; `web-shell`; `hosting` with `hosting-routing`), held by a spec or an open change's delta. A citation of another capability's living id is shown beside the module, not counted: one rule cited is not the module specified. Groups are ordered by the product rule (data loss, then security, then what a person sees), and each first group cites the residue file it came from. The drafts are `status: draft`; their tasks retag or write tests and are not part of this change.

## Risks / Trade-offs

- [The freeze blocks a real need] → A stated reason passes.
- [New requirements just describe the code] → The config's residue rule, and a reviewer reading the scenario's failure case.
- [Linking billing finds untested behaviour] → That is the value. Each gap becomes a test or a removed scenario.

## Migration Plan

Spec bytes first, then the core specs in steps, then the freeze last, after this change set's testing ids archive.

## Open Questions

None that change what gets built.
