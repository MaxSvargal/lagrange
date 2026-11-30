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
