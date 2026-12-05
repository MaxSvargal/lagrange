# Verification declarations

`Lagrange.Resource.Verification` records, per action, what it may answer,
what must hold after it, and why it has no examples.

```elixir
use Ash.Resource,
  extensions: [Lagrange.Resource, Lagrange.Resource.Verification]

verification do
  outcomes :withdraw, [:ok, {:invalid, :amount}]
  ensures :withdraw, {MyApp.Ledger.Checks, :balance_dropped?}
  untested :refund, "exercised only through the billing provider's sandbox"
end
```

- `outcomes` lists the results an action may give: `:ok`,
  `{:invalid, field}` and the like.
- `ensures` names a `{module, function}` postcondition. It is called as
  `fun(result, changeset)` after a create, update or destroy, and as
  `fun(result, query_or_input)` after a read or generic action, and
  answers a boolean.
- `untested` says, in words a reviewer can check, why an action has no
  examples. An action has `outcomes` or `untested`, never both.
- The build fails on an unknown action, an `ensures` that is not
  `{module, :function}`, or `outcomes` with `untested` on one action.

## At run time

`Lagrange.Verification.Runtime` checks each `ensures` after the action:

- `mode: :record` (the default) never stops the action. A failed
  postcondition emits `[:lagrange, :verification, :violated]` telemetry and
  goes to the configured recorder, an `Lagrange.Verification.Recorder`
  (`Lagrange.Verification.Recorder.Noop` when none is set).
- `mode: :assert` raises `Lagrange.Verification.Violated`. Set it in test:

```elixir
config :lagrange_resource, Lagrange.Verification.Runtime, mode: :assert
```

- Keep a postcondition cheap and free of side effects: it runs after
  every call of the action.

## Which test to write

Before writing any test, read "Which test to write" at the top of the `lagrange_test_kit`
usage rules: a derived suite first, then a declaration and a property, then an example table
(`use Lagrange.Examples, for: {Resource, :action}`), then the kit's compact case, and plain
ExUnit only with a reason in the file's header. This file names the derived suites and the
declarations they read.

## Derived suites for a product

- Name the product module once: `config :lagrange_resource, examples_product: MyApp.ExamplesProduct`,
  a module of `@behaviour Lagrange.Examples.Product` (`verification/FR-1233`).
- `use Lagrange.Examples.Domain, domain: D, derive: [:constraints, :identities, :read_back],
  lock: "test/derived.lock"` derives the refusals and pins their keys
  (`verification/FR-1235`, `verification/FR-1236`).
- `derive:` also takes `:references`: each create and update is run with another tenant's id in
  each accepted `belongs_to` onto a tenant resource and each argument the product lists in
  `references/0` as `{resource, action, argument, destination}`, and must refuse it and write
  nothing (`verification/FR-1588`). `:without_argument` reads each read without each optional
  argument and each one the product lists in `filter_arguments/0` as `{resource, action,
  argument}`, through `Ash.can?` and a real call, and fails on Ash's `nil` comparison warning,
  another tenant's row, or more rows than one value selects (`verification/FR-1589`). Both
  callbacks are optional; `Lagrange.Examples.Product.listed/2` reads one, or `[]`.
- A resource whose database check refuses a row drawn column by column (`check_constraints`)
  needs a builder: list it in the product's `seeds/0` and build it in `seed(resource,
  attributes, tenant)`, keeping every attribute given; without one its actions are named
  unbuildable (`verification/FR-9112`).
- An actor kind the policies let act in any tenant (a platform admin) goes in the product's
  `crosses_tenants/0`; `another_tenant` then runs as the first other kind, and with every kind
  listed it is reported, not derived (`verification/FR-9117`).
- The product module must declare `@behaviour Lagrange.Examples.Product` and every required
  callback: the suite does not compile otherwise (`verification/FR-9114`).
- A failed base fails each example derived from it with `<Resource>.<action>/generated failed:
  <error>`; fix the action's input, or take it out with a written example (`outcomes` in
  `verification`) or `skip:` with a reason (`verification/FR-9113`).
- An action whose policies refuse the member is skipped only when `test/access.matrix` (or
  `access_matrix:` under `config :lagrange_resource, Lagrange.Examples`) pins the member's rows
  of it as `refuse`; otherwise its base runs and fails with the policy breakdown, so a policy
  that starts refusing the member is red, not a green skip (`verification/FR-9116`).
- With no product in that config nor in a suite's `product:`, the module `:lagrange_kernel` names under `examples_product`
  (`Lagrange.Platform.TestSupport.ExamplesProduct`, the platform's accounts) serves: a platform
  package's domain runs its derived suite with no product file of its own.
- `use Lagrange.Examples.Matrix, domain: D` checks every action against every actor kind and
  tenant state, pinned in `test/access.matrix` (`verification/FR-1234`). Write both files with
  `MIX_ENV=test mix lagrange.examples.write`; a loosened row or a retired key needs
  `--change <id>`.
- `LagrangeTestKit.Laws.assert_laws(domains)` runs every derived law (`testing/FR-1264`);
  `use Lagrange.TestKit.Scope` gives a test its tenant, actor and scope (`testing/FR-1266`).
- `LAGRANGE_GATE=precommit` makes one real matrix call per action and decision and runs only
  touched resources (`verification/FR-1239`).

## Derived suites

The resource kit ships in the package's `test_kit/` directory, compiled only in `:test`. Each
suite below is derived from what the resource declares; write a hand test only for what no
declaration states (`testing/FR-1567`).

- `use Lagrange.Resource.Test.Isolation, domain: D`: two tenants per primary read, update and
  destroy; its functions are in `tenant_isolation.md`, "Testing". (check: kit_usage_rules)
- `use Lagrange.Resource.Test.Transitions, resource: R, callers: 8` races the callers of each
  action a `RequireState` guard holds and expects one winner (`testing/FR-038`). Its functions:
  `Transitions.guarded/1` (each guarded action that writes the state, with the states it
  requires), `Transitions.race/2,3` (one race) and `Transitions.one_winner/2` (`:ok` when one
  caller won and every other was refused naming a required state). (check: kit_usage_rules)
- `use Lagrange.TestKit.Scope` gives each test its `tenant`, `actor` and `scope`
  (`testing/FR-1266`): `@tag actor:` names the kind (`:system` turns authorization off) and
  `@tag tenant:` the tenant's state. `Scope.context/1,2` is the context its `setup` returns,
  `Scope.as/2` the same tenant for another kind, `Scope.elsewhere/1` a fresh tenant for the same
  kind, and `Scope.build/3` seeds a record in the context's tenant. (check: kit_usage_rules)
- The product module behind every derived suite: `Product.impl/0,1` (the given or configured
  module), `Product.check!/1` (it declares the behaviour and every required callback),
  `Product.actor!/3` and `Product.kind_actor!/3` (an actor of a kind in a tenant),
  `Product.bound_kind/1` (the kind `another_tenant` runs as), `Product.scope/3` (what an action
  takes as `scope:`), `Product.tenant_state!/3` (a tenant put into a state) and
  `Product.sandbox/2` (the test's database checkout). (check: kit_usage_rules)
- `Lagrange.Examples.build_given/2` builds the state an example runs on: `tenant`, `scope`,
  `actor` and each `given` record by name (`verification/FR-007`). A flow engine's
  implementation: `Flows.impl/0`, `Flows.impl!/1` (raises naming what needs it) and
  `Flows.flow?/1`. (check: kit_usage_rules)
- A test repo's pool size (`testing/FR-060`): `PoolSize.size/0,1,2` is the run's `max_cases`
  plus `PoolSize.reserve/0`, unless `LAGRANGE_TEST_POOL_SIZE` sets it; `PoolSize.max_cases/0,1,2`
  reads `--max-cases`, then `LAGRANGE_MAX_CASES`, then ExUnit's default. (check: kit_usage_rules)
