## 1. Identities follow the action (`verification/FR-9111`)

- [x] 1.1 Write `verification/FR-9111/S1` to `S4` first in `packages/lagrange_resource/test/lagrange/examples/identity_examples_test.exs` over Ets fixture resources `Code`, `Charge` and `Account` compiled with `Code.compile_string` (as `constraint_refusals_test.exs` does) under the product of `test/support/lagrange/resource/test/examples_product.ex`; S1, S3 and S4 are red on the base, which derives `/duplicate` for each. Then teach `derive(:identities, ...)` in `test_kit/lagrange/test_kit/examples/refusals.ex` to read `upsert?`, `upsert_identity`, `upsert_fields` and `accept`, add the `/upsert` check and the two summary reasons. {tokens: 60000}
  Fault-injection plan: derive `/duplicate` again for an upsert identity (caught by S1); check only the call's success, not the primary key and row count (caught by S2); fill a key the action does not accept straight into the changeset (caught by S3); drop the answered-by-upsert rule (caught by S4).
  Oracle: the primary keys and row count read back with `Ash.read!` from the fixture data layer, the summary entries as the run prints them, and the keys of the defined tests; none come from the derivation under test.
  Verify: `cd packages/lagrange_resource && mix test test/lagrange/examples/identity_examples_test.exs` green.
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/refusals.ex -- the identity of `upsert_identity` derived `/duplicate` again
  Caught-by: packages/lagrange_resource/test/lagrange/examples/identity_examples_test.exs:172 -- "an upsert keeps one row"
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/refusals.ex -- the upsert check read only the second call's success, not its primary key and the row count
  Caught-by: packages/lagrange_resource/test/lagrange/examples/identity_examples_test.exs:184 -- "an upsert that writes a second row fails"
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/refusals.ex -- a key the action does not accept went straight into the duplicate's input
  Caught-by: packages/lagrange_resource/test/lagrange/examples/identity_examples_test.exs:198 -- "a key the action does not take is reported"
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/refusals.ex -- the answered-by-upsert rule was dropped
  Caught-by: packages/lagrange_resource/test/lagrange/examples/identity_examples_test.exs:211 -- "an identity the upsert answers is reported"

## 2. Rows meet the database's checks (`verification/FR-9112`)

- [x] 2.1 Write `verification/FR-9112/S1` to `S3` first in `packages/lagrange_resource/test/lagrange/examples/check_constraint_seed_test.exs` over a Postgres fixture resource `Grant` on `Lagrange.Resource.TestRepo` with a migration in `priv/test_migrations` adding the check `left_within_bought`, using `Lagrange.Resource.Test.DataCase`; S1 and S2 are red on the base, where the seed breaks the check. Then add the optional callbacks `seeds/0` and `seed/3` to `Lagrange.Examples.Product`, the builder chain to `test_kit/lagrange/test_kit/examples/given.ex` for every row, and the unbuildable check through `AshPostgres.DataLayer.Info.check_constraints/1` to `generated.ex`. {tokens: 70000}
  Fault-injection plan: keep `Ash.Generator` first in the chain (caught by S1); define the action's tests although the resource is unbuildable (caught by S2); let the product's seed overwrite the example's own `state` (caught by S3).
  Oracle: Postgres itself refuses a row that breaks `left_within_bought`; the test reads `state` of the acted-on row back from the database and the summary and test names from the run, not from the builder.
  Verify: `cd packages/lagrange_resource && mix test test/lagrange/examples/check_constraint_seed_test.exs` green.
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/given.ex -- `Ash.Generator` came first in the builder chain, before the product's seed
  Caught-by: packages/lagrange_resource/test/lagrange/examples/check_constraint_seed_test.exs:141 -- "a product's seed meets the check"
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generated.ex -- the action's tests were defined although its row has a check no builder answers
  Caught-by: packages/lagrange_resource/test/lagrange/examples/check_constraint_seed_test.exs:150 -- "a check no builder answers is unbuildable, not failed"
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/given.ex -- the product's seed got the row without the example's own attributes, so its default `state` overwrote `:closed`
  Caught-by: packages/lagrange_resource/test/lagrange/examples/check_constraint_seed_test.exs:166 -- "the example's own value survives the product's seed"

## 3. A failed base is one cause (`verification/FR-9113`)

- [x] 3.1 Write `verification/FR-9113/S1` and `S2` first in `packages/lagrange_resource/test/lagrange/examples/failed_base_test.exs`: the fixture `Order` suite runs in a nested ExUnit run whose results the test reads, twice, under two different seeds; S1 is red on the base, where `title/max_length` says "expected the invalid error". Then add the once-only base outcome to the companion (`domain.ex`, `generated.ex`) and make every dependant, refusals included (`refusals.ex`), ask it before running. {tokens: 60000}
  Fault-injection plan: run the dependant's action even when the base failed (caught by S1, whose message must not hold "expected the invalid error"); read the base outcome only when the base test ran first (caught by S1 under the second seed); treat a passing base as failed (caught by S2).
  Oracle: the failure messages and states the nested ExUnit run reports for each test key, against the raising and truncating changes the fixture holds.
  Verify: `cd packages/lagrange_resource && mix test test/lagrange/examples/failed_base_test.exs` green.
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generated.ex -- `ensure!/3` let a dependant run its action on a failed base
  Caught-by: packages/lagrange_resource/test/lagrange/examples/failed_base_test.exs:146 -- "one failing base names itself in every derived failure"
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generated.ex -- `outcome/2` read the base outcome only when the base test had run and stored it first; seed 1 runs `another_tenant` before the base
  Caught-by: packages/lagrange_resource/test/lagrange/examples/failed_base_test.exs:146 -- "one failing base names itself in every derived failure"
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generated.ex -- `ensure!/3` treated a passing base as failed
  Caught-by: packages/lagrange_resource/test/lagrange/examples/failed_base_test.exs:166 -- "a derived example of a passing base keeps its own failure"

## 4. The product module is checked at compile time (`verification/FR-9114`)

- [x] 4.1 Write `verification/FR-9114/S1` to `S3` first in `packages/lagrange_resource/test/lagrange/examples/product_behaviour_test.exs`, compiling suites with `Code.compile_string` and asserting on the raised `CompileError`; S1 and S2 are red on the base, which compiles. S3 sets `examples_product` with `Application.put_env` and restores it on exit (`async: false`). Then add `Lagrange.Examples.Product.check!/1` and call it from the `__using__` of each derived suite. {tokens: 35000}
  Fault-injection plan: check only `@behaviour`, not the callbacks (caught by S1); check only the callbacks (caught by S2); check only an explicit `product:` (caught by S3).
  Oracle: the `CompileError` message and the absence of the companion module (`Code.ensure_loaded?/1` false), observed from outside the compile.
  Verify: `cd packages/lagrange_resource && mix test test/lagrange/examples/product_behaviour_test.exs` green.
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/product.ex -- `check!/1` checked only `@behaviour`, not the required callbacks
  Caught-by: packages/lagrange_resource/test/lagrange/examples/product_behaviour_test.exs:89 -- "a missing callback fails the compile"
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/product.ex -- `check!/1` checked only the required callbacks, not `@behaviour`
  Caught-by: packages/lagrange_resource/test/lagrange/examples/product_behaviour_test.exs:97 -- "a module without the behaviour fails the compile"
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/product.ex -- `check!/1` checked only an explicit `product:`, not the configured module
  Caught-by: packages/lagrange_resource/test/lagrange/examples/product_behaviour_test.exs:105 -- "the configured module is checked too"

## 5. Only value-refusing constraints are candidates (`verification/FR-9115`)

- [x] 5.1 Write `verification/FR-9115/S1` and `S2` first in `packages/lagrange_resource/test/lagrange/examples/value_constraints_test.exs`; S1 is red on the base, whose summary names `due_at`. Then add the shape-constraint list to `test_kit/lagrange/test_kit/examples/refusals.ex` and drop those constraints in `breakable?` before the fallback. {tokens: 25000}
  Fault-injection plan: drop the whole fallback instead of the listed constraints (caught by S2 and by `verification/FR-1235/S3` in `constraint_refusals_test.exs`); list `nil_items?` as a shape constraint (caught by S2).
  Oracle: the summary lines the run prints and the test keys it defines, against the attribute constraints written in the fixture.
  Verify: `cd packages/lagrange_resource && mix test test/lagrange/examples/value_constraints_test.exs test/lagrange/examples/constraint_refusals_test.exs` green.
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/refusals.ex -- `breakable?/2` dropped the whole fallback instead of the listed shape constraints
  Caught-by: packages/lagrange_resource/test/lagrange/examples/value_constraints_test.exs:84 -- "a value constraint of an Ash type is still reported"
  Caught-by: packages/lagrange_resource/test/lagrange/examples/constraint_refusals_test.exs:214 -- "a constraint no value can break is in the summary and fails nothing"
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/refusals.ex -- `@shapes` listed `nil_items?` as a shape constraint
  Caught-by: packages/lagrange_resource/test/lagrange/examples/value_constraints_test.exs:84 -- "a value constraint of an Ash type is still reported"

## 6. The member-refused check uses the product's scope (`verification/FR-9116`)

- [x] 6.1 Write `verification/FR-9116/S1` and `S2` first in `packages/lagrange_resource/test/lagrange/examples/probe_scope_test.exs` with a fixture product whose `scope/2` puts a desk in the shared context and a fixture policy that reads it; S1 is red on the base, which names the create as refused. Then build the probe scope at `test_kit/lagrange/test_kit/examples/generated.ex` through `Product.scope/3`. {tokens: 25000}
  Fault-injection plan: keep the bare `%Lagrange.Scope{}` (caught by S1); answer every probe true (caught by S2).
  Oracle: the summary lines and the base example's result in the run, against a policy written in the fixture, not the probe's own answer.
  Verify: `cd packages/lagrange_resource && mix test test/lagrange/examples/probe_scope_test.exs` green.
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generated.ex -- `refused?/3` kept the bare `%Lagrange.Scope{}` for the probe
  Caught-by: packages/lagrange_resource/test/lagrange/examples/probe_scope_test.exs:130 -- "a policy that reads the product's scope admits the member"
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generated.ex -- `refused?/3` answered every probe as not refused
  Caught-by: packages/lagrange_resource/test/lagrange/examples/probe_scope_test.exs:139 -- "a policy that refuses every actor is still named"
  Fault-injection: packages/lagrange_kernel/test_kit/lagrange/test_kit/examples_product.ex -- `scope/2` read the unsaved probe tenant back from the database, so the probe raised and named no billing write refused to a member
  Caught-by: packages/lagrange_billing/test/lagrange/billing/derived_examples_test.exs:65 -- "Lagrange.Billing.Plan.seed generated" (39 failures of the billing domain suite)

## 7. The another-tenant example runs as a bound kind (`verification/FR-9117`)

- [x] 7.1 Write `verification/FR-9117/S1` to `S3` first in `packages/lagrange_resource/test/lagrange/examples/another_tenant_kind_test.exs` over a fixture product with `crosses_tenants/0` and a fixture resource whose policy bypasses for `:admin`; S1 is red on the base, whose `another_tenant` runs as `:admin` and writes. Then add the optional callback `crosses_tenants/0` to `Lagrange.Examples.Product`, pick the actor in the `tenant` helper of `test_kit/lagrange/test_kit/examples/derive.ex` and `given.ex`, and add the summary reason. {tokens: 40000}
  Fault-injection plan: keep the member kind for `another_tenant` (caught by S1); pick the bound kind by asking `Ash.can?` instead of the declaration (caught by S2, whose policy lets the clerk cross once its check is gone); derive the example when every kind crosses (caught by S3).
  Oracle: the rows read back from the other tenant's fixture data and the run's results and summary lines; the expected refusal comes from the fixture policy text, never from `Ash.can?`.
  Verify: `cd packages/lagrange_resource && mix test test/lagrange/examples/another_tenant_kind_test.exs` green.
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/given.ex -- `actor(:other_tenant, ...)` kept the member kind
  Caught-by: packages/lagrange_resource/test/lagrange/examples/another_tenant_kind_test.exs:147 -- "a crossing member hands the example to a bound kind"
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/derive.ex -- `tenant/4` derived the example only when `Ash.can?` refused some kind in another tenant, not by `crosses_tenants/0`
  Caught-by: packages/lagrange_resource/test/lagrange/examples/another_tenant_kind_test.exs:157 -- "the bound kind still catches a missing tenant check"
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/derive.ex -- `tenant/4` derived the example when every kind crosses
  Caught-by: packages/lagrange_resource/test/lagrange/examples/another_tenant_kind_test.exs:168 -- "no bound kind is reported"

## 8. Laws name what no kit covers (`testing/FR-1641`)

- [x] 8.1 Write `testing/FR-1641/S1` and `S2` first in `packages/lagrange_test_kit/test/lagrange_test_kit/laws_uncovered_test.exs` with a fixture extension and a `Memo` resource added to `test/support/kit_test.ex`, running each laws module in a nested ExUnit run; both are red on the base, which plans no test for `Memo`. Then keep uncovered resources in `plan` of `lib/lagrange_test_kit/laws.ex`, define the skipped test per resource and the one failing test for an empty plan, reusing the kits check's uncovered set. {tokens: 35000}
  Fault-injection plan: skip without a reason (caught by S1, which reads the reason); skip the empty module instead of failing it (caught by S2); drop the covered resource's laws (caught by S1).
  Oracle: the test count, tags, skip reasons and failure message of the nested ExUnit run, against the fixture domain and kit.
  Verify: `cd packages/lagrange_test_kit && mix test test/lagrange_test_kit/laws_uncovered_test.exs` green.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/laws.ex -- the uncovered resource's test was tagged `skip: true`, with no reason
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/laws_uncovered_test.exs:44 -- "an uncovered resource is skipped with its reason"
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/laws.ex -- a module with no law skipped each uncovered resource instead of failing
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/laws_uncovered_test.exs:58 -- "a module with no law at all fails"
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/laws.ex -- the covered resource's laws were dropped when a resource was uncovered
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/laws_uncovered_test.exs:44 -- "an uncovered resource is skipped with its reason"
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/laws.ex -- the skip reason left out the uncovered extensions
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/laws_uncovered_test.exs:44 -- "an uncovered resource is skipped with its reason"

## 9. Billing with no hand skips

- [x] 9.1 Add a product seed for `CreditGrant` (`seeds/0`, `seed/3` setting `credits_left` within `credits`) to billing's test support product, where the suite derives `Subscription.start`, give it a written example or `skip:` with its reason as the `verification/FR-9113` message says, and remove the two `CreditGrant` `skip:` entries from `packages/lagrange_billing/test/lagrange/billing/derived_examples_test.exs`. Its `# guards:` line names `verification/FR-9112`. {tokens: 30000}
  Fault-injection plan: drop the `CreditGrant` seed (caught by the suite naming `CreditGrant.read` and `CreditGrant.spendable` unbuildable with `credits_left_within_credits`, and by their missing test keys).
  Oracle: the billing database's own check and the suite's results.
  Verify: `cd packages/lagrange_billing && mix test test/lagrange/billing/derived_examples_test.exs` green, with no `CreditGrant` action in the summary as skipped or unbuildable.
  Fault-injection: packages/lagrange_billing/test/lagrange/billing/derived_examples_test.exs -- the product's `seeds/0` listed no `CreditGrant`, so `CreditGrant.read`, `spendable`, `draw` and `refund` went unbuildable
  Caught-by: packages/lagrange_billing/test/lagrange/billing/derived_examples_test.exs:65 -- "derived keys hold the lock" (each key of `CreditGrant.read`, `spendable`, `draw` and `refund` no longer derived)
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/given.ex -- the bound kind was built through `Product.actor!/3`, which reads a kind named `:member` as the member kind, so `another_tenant` ran as the platform admin
  Caught-by: packages/lagrange_billing/test/lagrange/billing/derived_examples_test.exs:65 -- "Lagrange.Billing.BillingAccount.ensure another_tenant" and the four other `another_tenant` writes of the probe's fault 9

## 10. Measurement

- [x] 10.1 {no-behavior: measurement only} Run billing's derived suite five times and add a row to `docs/agents/measurements.md` with `MEASURED <date>`: derived examples, passes per run and distinct failures by cause. Verify no failure is one of the 27 kit faults of design.md, Evidence. (Rewritten by SCR-001: the probe's DSL mutation has no tool in the repository.) {tokens: 20000}
  Evidence: `docs/agents/measurements.md`, MEASURED 2026-12-01 row under the derived tests heading: 169 of 169 in each of 5 runs, 0 failures.

## 11. Usage rules and surface

- [x] 11.1 {no-behavior: docs} Add `seeds/0`, `seed/3` and `crosses_tenants/0`, the compile check, the failed-base message and the laws skip to the usage rules and changelogs of `lagrange_resource` and `lagrange_test_kit`, and refresh the surface snapshots. Verify `mix gatehouse.step package_surface` passes and `mix gatehouse.api` matches its snapshots. {tokens: 15000}

## 12. Gates

- [x] 12.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate fix-the-derivation-faults-the-billing-probe-found --strict`, and the commit gate. Verify each exits 0. {tokens: 10000}
  Evidence: 2026-12-01 after merging main bf7130298d: `mix gatehouse.openspec.ids` 0 collisions, `mix openspec.check` passed, `openspec validate --strict` valid, `mix gatehouse.step rule_checks` passed (the base red the lane saw was fixed on main by ffrules-1201); the commit gate's remaining steps run as the hotfix's step:affected on 178.
