## Context

`derive-a-products-tests-from-its-declarations` (approved) gives a product derived examples: `use Lagrange.Examples.Domain, domain: ..., product: ...` builds a companion module per resource with a base example per action (`<Resource>.<action>/generated`), the access matrix, refusals for constraints and identities, read-backs and a summary of what it did not derive. Its code is on `lane/products-1130`; this draft cites it at `lagrange@94a7353a11`, the head the probe ran. `LagrangeTestKit.Laws` (`derive-verification-from-declarations`, approved) runs every kit law that covers a domain's resources.

On 2026-11-30 the billing domain was mounted in a throwaway probe outside this repository, with a product module whose member kind is `platform_admin`, and then mutated. The probe files stay on the owner's Mac (`kitfaults-probe`: `probe_product.exs`, `derived_probe_test.exs`, `green_domain.exs`, `derived_green_test.exs`, `kits_probe_test.exs`); this change copies none of them.

## Best practices applied

- **A test's oracle never comes from the system under test.** An expected outcome is read from the declarations (identity, upsert identity, accept list, check constraint, product callbacks), never by asking the policy or the action under test what it will do. So `crosses_tenants/0` is declared by the product, not probed with `Ash.can?` (D7).
- **Build test data through declared builders, not field by field.** Rows come from one builder chain the product controls (D2), as factories do; a database invariant across columns is the builder's job, not the kit's guess.
- **Fail at compile time when the input is wrong.** A product module that is not one is a compile error naming what is missing (D4).
- **Report the root cause once.** A failed base is the cause; its dependants say so and stop (D3).
- **Never skip silently, never loosen a guard.** Every example that is not derived or not run is named with its reason in the summary or as an ExUnit skip with a reason (D1, D2, D5, D7, D8). No fix turns an expected refusal into a pass by not checking it.

## Evidence

MEASURED 2026-11-30 on the owner's Mac, `lagrange@94a7353a11`, `lagrange_billing` mounted with `use Lagrange.Examples.Domain` and the probe's product module (member kind `platform_admin`):

- 182 derived examples; over five runs 152 to 159 passed.
- 32 distinct failures over the five runs: 27 from the kit, 5 from the probe's member choice, 0 billing defects (each was read against the resource and the hand suite).
- Mutation of five billing resource files, 134 mutants: the derived set killed 34, the hand suite 49, both together 66. The derived set alone kills 17 the hand suite misses.

| Failures | Examples | Cause | Fault |
| --- | --- | --- | --- |
| 8 | `Plan.seed/unique_key`, `BillingAccount.ensure/one_per_provider`, `BillingAccount.ensure/unique_customer`, `SubscriptionCharge.open/unique_key`, `SubscriptionCharge.open/unique_payment`, `CreditPurchase.open/unique_payment`, `CreditGrant.grant/one_per_payment`, `CreditDraw.settle/one_per_period` (each `/duplicate`) | a duplicate derived for an action that upserts on the identity, or for keys the action does not accept | 1, 2 |
| 15 | every derived example of `CreditGrant.read`, `CreditGrant.spendable`, `CreditGrant.draw`, `CreditGrant.refund` | the seeded grant breaks `credits_left_within_credits` | 3 |
| 4 | `Subscription.start/generated` and the three examples derived from it | `SettleStartCharge` raises `NotFound`; each dependant fails with its own misleading message | 4 |
| 5 | `another_tenant` of `BillingAccount.ensure`, `SubscriptionCharge.open`, `CreditPurchase.open`, `CreditGrant.grant`, `CreditDraw.settle` | the probe's member is a platform admin, whom the billing policies let act in any tenant | 9 |

The other five faults showed up while the probe was being built and read, not among the 32:

- A probe product module that missed a callback compiled and failed all 182 examples at run time instead of at compile time (fault 5).
- `kits_probe_test.exs` printed one kit (`Verification`) and 44 extensions with none; the billing laws module planned zero tests and passed (fault 6).
- The summary named, as constraints the generator cannot invert, constraints that only cast or store a value, which adds lines a person reads for nothing (fault 7).
- `generated.ex` asked `Ash.can?` in `%Lagrange.Scope{tenant: tenant, actor: actor}`, while the probe product built its scope with `scope/2` through `Lagrange.Scope.for_tenant` (fault 8).

Code read at `lagrange@94a7353a11`:

- `lagrange@94a7353a11:packages/lagrange_resource/test_kit/lagrange/test_kit/examples/refusals.ex:73`: identities derive a duplicate per identity and create action, with no look at `upsert_identity` or the accept list; line 247 of `refusals.ex` checks the duplicate and line 257 of `refusals.ex` merges the input.
- `lagrange@94a7353a11:packages/lagrange_resource/test_kit/lagrange/test_kit/examples/refusals.ex:153`: `breakable?`, whose fallback at line 159 of `refusals.ex` takes any constraint outside the known lists.
- `lagrange@94a7353a11:packages/lagrange_resource/test_kit/lagrange/test_kit/examples/given.ex:148`: `seed/3` seeds through `Ash.Generator.seed_generator()` (line 157 of `given.ex`); a configured generator is used only for parents (line 249 of `given.ex`, line 260 of `given.ex`).
- `lagrange@94a7353a11:packages/lagrange_resource/test_kit/lagrange/test_kit/examples/domain.ex:152`: the base runs as an ordinary test; line 212 of `refusals.ex` builds its own base row again with `Given.build(companion, :generated)`, so a base failure repeats under every dependant.
- `lagrange@94a7353a11:packages/lagrange_resource/test_kit/lagrange/test_kit/examples/product.ex:46`: `def impl(product) when is_atom(product), do: product`.
- `lagrange@94a7353a11:packages/lagrange_test_kit/lib/lagrange_test_kit/laws.ex:73`: `plan` maps resources to their laws and drops a resource with none.
- `lagrange@94a7353a11:packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generated.ex:98`: the probe scope.
- `lagrange@94a7353a11:packages/lagrange_resource/test_kit/lagrange/test_kit/examples/derive.ex:111`: `another_tenant` with `actor: :other_tenant`, which line 132 of `given.ex` resolves to the member kind of another tenant.
- `lagrange@94a7353a11:packages/lagrange_billing/test/lagrange/billing/derived_examples_test.exs:9`: billing's own derived suite skips `CreditGrant` `:read` and `:spendable` by hand because of the check.

## Decisions

- **D1. Identities read the action, not only the resource (`verification/FR-9111`).** The kit reads `upsert?`, `upsert_identity`, `upsert_fields` and `accept` from the action. Upsert on this identity gives `<identity>/upsert`: a second create with the same identity values must return the first row's primary key, leave one row with those values, and keep every field outside `upsert_fields` as the first row had it. That is the upsert's contract, so the example still catches an upsert that inserts (S2). A key the action cannot set (not accepted, not the tenant attribute) makes the duplicate unbuildable: it is reported, not faked by writing the key past the action. An identity whose keys include the upsert identity's keys is answered by the upsert and reported, since a duplicate on it upserts by construction. Rejected: deriving the duplicate and expecting success, which would assert the opposite of `verification/FR-1235` without a declaration saying so.
- **D2. One builder chain for every row (`verification/FR-9112`).** First the product's optional `seed(resource, attributes, tenant)` for resources in its optional `seeds/0`; else the resource's generator in the configured `generators:` namespace, today used for parents only (line 260 of `given.ex`), now for every row; else `Ash.Generator`'s seed. The example's own attributes are passed in and must survive (S3), so a seed cannot hide the state a `from_<state>` example needs. A resource with `check_constraints` (read at compile time through `AshPostgres.DataLayer.Info.check_constraints/1`; `lagrange_resource` already depends on `ash_postgres`) and no product or generator builder makes each action that needs it unbuildable, reported with the constraint names, not run. Rejected: parsing the check's SQL to solve it, which is a SQL solver for one fault; and retrying random seeds, which makes a flake.
- **D3. The base outcome is computed once per action, whichever test asks first (`verification/FR-9113`).** ExUnit shuffles the tests of a module by its seed, so no dependant may count on the base having run. Each companion keeps the base outcome per action in a once-only cache keyed by the run, the companion and the action: the base example and each dependant (the access cells, `another_tenant`, refusals, read-backs) ask it, and the first ask runs the base action in a sandbox of its own. On a failed base a dependant flunks with `<Resource>.<action>/generated failed: <error>` and does not run its action; the base example reports the error itself. Refusals stop building their own base row through a second path (line 212 of `refusals.ex`) and use the same builder. The message also says that a written example (`verification/FR-001`) or `skip:` with a reason takes the action out, which is what billing needs for `Subscription.start`. Rejected: relying on definition order, which the shuffle breaks; and a precondition hook per action, which is a second way to write examples.
- **D4. `Lagrange.Examples.Product.check!/1` at compile time (`verification/FR-9114`).** The suites' `__using__` calls it with the given or configured module: `Code.ensure_compiled!/1`, the `@behaviour` attribute, and each required callback through `function_exported?/3`. A miss raises `CompileError` naming the module and what is missing. `impl/1` stays for run time, now after the check.
- **D5. Shape constraints are data (`verification/FR-9115`).** One module attribute lists the constraints of Ash's own types that only cast, trim, shape or store a value; `breakable?` drops them before its fallback. Every other constraint, including a custom type's, still goes to the fallback and is broken or reported, so `verification/FR-1235/S3` holds unchanged.
- **D6. The probe uses the product's scope (`verification/FR-9116`).** line 98 of `generated.ex` calls `Product.scope/3` (the product's `scope/2`, or `%Lagrange.Scope{}` when it defines none), the same scope the examples run in. Without it, a policy that reads the scope's shared context refuses at compile time and the action is wrongly reported as refused.
- **D7. `crosses_tenants/0` is declared, not probed (`verification/FR-9117`).** Asking `Ash.can?` whether the member may act in another tenant would take the oracle from the policy under test, so a missing tenant check would pass. The product declares which kinds cross tenants; `another_tenant` runs as the first kind of `actor_kinds/0` that does not, and keeps its key so the derived-key lock (`verification/FR-1236`) does not churn. With every kind crossing, the example is reported, not run.
- **D8. Laws say what they do not cover (`testing/FR-1641`).** `plan` keeps uncovered resources and the module defines one `@tag skip: reason` test per such resource, naming the resource and the uncovered extensions, read from the same uncovered set the kits check of `testing/FR-1267` computes. When no resource has a law, the module defines one failing test instead, so a laws module cannot pass empty. Rejected: a compile error, which would stop a package from mounting the laws module before its kits exist; the gate on coverage stays with `run-the-kits-check-in-the-gate` (`testing/FR-1542`).

## Risks

- [A kind outside `crosses_tenants/0` may be refused by its role, not by its tenant, so `another_tenant` passes for the wrong reason] -> the access matrix of `verification/FR-1234` runs that kind in its own tenant and shows whether its role admits it; a product picks the bound kind by putting it first in `actor_kinds/0`.
- [A product's `seed/3` that ignores the attributes it is given] -> S3 of `verification/FR-9112` catches it for `from_<state>` examples, and the base example's own assertions read the row back.
- [The once-only base run adds a sandbox per action and could leak state between tests] -> it runs in its own sandbox checkout and keeps only the outcome (ok, or the error), never the row; FR-9113/S1 runs under two different seeds in the implementing task.
- [Billing's derived suite turns red when its two skips go] -> the billing task adds the `CreditGrant` seed in the same task, and the final measurement records the before and after counts.
- [The shape list misses a constraint a future Ash type adds] -> it falls to the fallback and is reported, the safe side: an extra summary line, never a lost refusal.
