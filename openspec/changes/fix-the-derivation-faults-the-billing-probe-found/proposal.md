## Why

On 2026-11-30 a probe ran the derived examples of `derive-a-products-tests-from-its-declarations` over `lagrange_billing` with the member kind set to `platform_admin` (design.md, Evidence). Of 182 derived examples, 152 to 159 passed over five runs. The 32 distinct failures held no billing defect: 27 came from the kit, 5 from the probe's choice of member. The derived set killed 34 of 134 mutants over five billing files, the hand suite 49, both together 66, so the derived set adds kills the hand suite misses, and every false failure costs a person a read before they can trust it.

The kit faults, read on `lane/products-1130` at `94a7353a11`:

- A create that upserts on an identity gets a duplicate refusal it can never meet (`lagrange@94a7353a11:packages/lagrange_resource/test_kit/lagrange/test_kit/examples/refusals.ex:73`): 8 failures such as `Plan.seed/unique_key/duplicate: expected the invalid error ... got a written row`, from `upsert_identity` at `lagrange@94a7353a11:packages/lagrange_billing/lib/lagrange/billing/plan.ex:127`. The same derivation also builds duplicates for identity keys the action does not accept, as `SubscriptionCharge.open` with `:ref` (`lagrange@94a7353a11:packages/lagrange_billing/lib/lagrange/billing/subscription_charge.ex:234`).
- A seeded row draws each attribute on its own (`lagrange@94a7353a11:packages/lagrange_resource/test_kit/lagrange/test_kit/examples/given.ex:148`), so the check `credits_left_within_credits` (`lagrange@94a7353a11:packages/lagrange_billing/lib/lagrange/billing/credit_grant.ex:22`) refuses it: 15 `CreditGrant` failures, "must stay between 0 and the credits bought". The only product hook builds parents (`lagrange@94a7353a11:packages/lagrange_resource/test_kit/lagrange/test_kit/examples/given.ex:249`), and billing's own suite skips two actions by hand for it (`lagrange@94a7353a11:packages/lagrange_billing/test/lagrange/billing/derived_examples_test.exs:9`).
- A base example that cannot run takes every example derived from it down with misleading messages (`lagrange@94a7353a11:packages/lagrange_resource/test_kit/lagrange/test_kit/examples/domain.ex:152`, `lagrange@94a7353a11:packages/lagrange_resource/test_kit/lagrange/test_kit/examples/refusals.ex:212`): 4 `Subscription.start` failures from one `NotFound` raised by `SettleStartCharge` (`lagrange@94a7353a11:packages/lagrange_billing/lib/lagrange/billing/subscription.ex:199`).
- `Lagrange.Examples.Product.impl/1` takes any atom (`lagrange@94a7353a11:packages/lagrange_resource/test_kit/lagrange/test_kit/examples/product.ex:46`), so a product module that misses the behaviour fails at run time, 182 failures, instead of at compile time.
- `LagrangeTestKit.Laws` plans zero tests without a word when no kit covers a resource's extensions (`lagrange@94a7353a11:packages/lagrange_test_kit/lib/lagrange_test_kit/laws.ex:73`): only `Verification` has a kit, 44 extensions have none, and billing's laws module planned nothing.
- Every constraint of a type outside the kit's lists is a refusal candidate (`lagrange@94a7353a11:packages/lagrange_resource/test_kit/lagrange/test_kit/examples/refusals.ex:159`), so constraints that only cast or store a value fill the summary as "the generator cannot invert".
- The compile-time check that a member is refused asks `Ash.can?` in a bare `Lagrange.Scope` (`lagrange@94a7353a11:packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generated.ex:98`), not in the product's `scope/2`.
- The `another_tenant` example always runs as the member kind of another tenant (`lagrange@94a7353a11:packages/lagrange_resource/test_kit/lagrange/test_kit/examples/derive.ex:107`), so a member whose policies bypass tenants by design is expected refused: the 5 probe failures (`BillingAccount.ensure`, `SubscriptionCharge.open`, `CreditPurchase.open`, `CreditGrant.grant`, `CreditDraw.settle`).

## What Changes

- **Identity examples follow the action (`verification/FR-9111`).** An action that upserts on an identity gets an `<identity>/upsert` example: one row, the first row's key, fields outside `upsert_fields` unchanged. An identity whose keys the action does not take, or that the action's upsert answers, is named in the summary instead of derived.
- **Rows meet the database's checks (`verification/FR-9112`).** Every row an example needs is built by the product's optional `seed/3` for the resources it lists in `seeds/0`, else by the configured generator, else by `Ash.Generator`. A resource with a database check and no builder makes its actions unbuildable, named in the summary, instead of failing at run time.
- **A failed base is one cause (`verification/FR-9113`).** Each example derived from a failed base fails naming the base and its error and does not run its own action.
- **The product module is checked at compile time (`verification/FR-9114`).** A suite whose product module lacks the behaviour or a required callback does not compile, and the error names what is missing.
- **Only value-refusing constraints are candidates (`verification/FR-9115`).** The constraints of Ash's own types that only cast, trim, shape or store a value are neither derived nor reported.
- **The member-refused check uses the product's scope (`verification/FR-9116`).**
- **The another-tenant example runs as a kind tenant policies bind (`verification/FR-9117`).** A product names the kinds that cross tenants in the optional `crosses_tenants/0`; the example then runs as the first bound kind, and with none the summary says so.
- **A laws module says what it does not cover (`testing/FR-1641`).** An uncovered resource is a skipped test with its reason, and a module with no law at all fails.
- **Billing runs with no hand skips.** `lagrange_billing`'s derived suite drops its two `skip:` entries and gets a seed for `CreditGrant`; the probe is run again and its counts recorded.

No fix skips an example to get green. Every example that is not derived or not run is named in the run's summary with its reason.

## Overlap with other changes

- `derive-a-products-tests-from-its-declarations` (approved, being built on `lane/products-1130`): owns the product module and its actor kinds and tenant states (`verification/FR-1233`), the access matrix (`verification/FR-1234`), the refusals, duplicates and read-backs (`verification/FR-1235`, whose S3 report this change keeps) and the derived-key lock (`verification/FR-1236`). This change builds on that code and adds three optional callbacks (`seeds/0`, `seed/3`, `crosses_tenants/0`) to its behaviour; it changes none of its scenarios. Fault 9 was checked against it: `verification/FR-1233/S1` expects `another_tenant` refused for a member and `verification/FR-1234` decides each kind within one tenant, so neither covers a member that crosses tenants. Fault 9 stays here.
- `derive-verification-from-declarations` (approved): owns the kits, `use LagrangeTestKit.Laws` and the kits check (`testing/FR-1267`). `testing/FR-1641` adds only what the laws module itself reports for an uncovered resource.
- `run-the-kits-check-in-the-gate` (draft, `testing/FR-1542`, not on `dev1/main`): owns failing a gate on an extension with no kit. This change does not gate on coverage; it only stops a laws module from passing empty.
- `use-the-kit-cases-without-a-product-case` (draft): mounts derived suites with the product module from config; the compile check of `verification/FR-9114` then covers that module too, with no change to that draft.
- `teach-a-product-agent-the-test-kit` (draft): its `kit_usage_rules` rule checks the usage rules this change extends with the three callbacks; no rule is added here.
- `run-mutation-testing-on-demand-and-weekly`, `hold-a-change-from-its-spec-file`, `read-a-changes-status-before-dependencies-load` and `ship-conformance-kits-with-dsl-packages` name `testing/FR-1267`, `testing/FR-1271` or the laws module only in passing; none owns a fault listed here.

## Non-Goals

- Fixing the probe's product module: its `member/0` choice of `platform_admin` is answered by `crosses_tenants/0`, not by changing the probe.
- Gating on kit coverage or writing kits for the 44 uncovered extensions: `run-the-kits-check-in-the-gate` and the packages' own kits.
- Deriving refusals for constraints the generator cannot break today (such as `nil_items?`): they stay reported.
- A precondition hook for actions such as `Subscription.start` that need a row a change looks up: a written example (`verification/FR-001`) covers such an action, and the base failure now says so once.
- Any change to billing's resources: the probe found no billing defect.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-9111` to `FR-9117`.
- `testing`: adds `testing/FR-1641`.

## Consumers

- Lagrange: `packages/lagrange_billing/lib/lagrange/billing/credit_grant.ex` and the billing domain's derived suite, which loses its two hand `skip:` entries for `CreditGrant` once `seed/3` builds a grant that meets `credits_left_within_credits`; `packages/lagrange_test_kit/lib/lagrange_test_kit/laws.ex`, whose modules stop passing empty.
  Cost: one product seed in billing's test support, three optional callbacks, and a few more summary lines per suite.
  Escape hatch: every callback is optional; a product that defines none gets today's builders and today's `another_tenant` actor, and `skip:` with a reason still takes any action out.
- RESHER through its pin: its derived suites, mounted with `use Lagrange.Examples.Domain`, meet the same kinds of upserts on an identity, database checks and admin kinds that act in any tenant; each fix removes a false failure it would otherwise skip by hand.
  Cost: a `seeds/0` and `crosses_tenants/0` in its product module where its resources need them.
  Escape hatch: as for Lagrange.

## Impact

- `lagrange_resource` test kit: `Lagrange.Examples.Refusals` (identities, constraint candidates), `Lagrange.Examples.Given` (row builders), `Lagrange.Examples.Generated` (check-constraint unbuildable, probe scope), `Lagrange.Examples.Domain` (failed base, product check), `Lagrange.Examples.Product` (check and three optional callbacks), `Lagrange.Examples.Derive` (`another_tenant` actor).
- `lagrange_test_kit`: `LagrangeTestKit.Laws`.
- `lagrange_billing`: its derived suite and a product seed in its test support.
- Usage rules and changelogs of `lagrange_resource` and `lagrange_test_kit`.
