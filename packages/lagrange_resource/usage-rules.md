# lagrange_resource usage rules

The Ash resource kernel of a Lagrange platform: every persisted resource
says whether it is tenant-isolated, reads and writes through a tenant
scope, and guards its state transitions. The checks run at compile time
and fail the build. `Lagrange.Resource` declares and verifies and injects
nothing; a resource adopts its tenant plumbing by naming
`Lagrange.Resource.TenantOwned`.

## Every resource

```elixir
use Ash.Resource,
  domain: MyApp.Catalog,
  data_layer: AshPostgres.DataLayer,
  authorizers: [Ash.Policy.Authorizer],
  extensions: [Lagrange.Resource],
  fragments: [Lagrange.Resource.PlatformRepo]

tenant_isolation do
  isolated?(true)
end

policies do
  policy always() do
    authorize_if expr(tenant_id == ^context(:tenant_id))
  end
end
```

- Adopt `Lagrange.Resource` and declare `tenant_isolation`. There is no
  default: a resource with `tenant_id` or `owner_ref` and no declaration
  fails the build.
- Take the repo from the `Lagrange.Resource.PlatformRepo` fragment; never set
  `repo` in a resource. Keep `data_layer: AshPostgres.DataLayer` on the
  resource itself.
- Call tenant-scoped actions with `scope: scope`, an `Lagrange.Scope`. It
  carries the actor, the tenant and the `tenant_id` context the policies
  compare against; a hand-built `tenant:` or `context:` misses one of them.

## An L1 domain

An L1 domain declares `use Lagrange.Domain, ash: [...], boundary: [...]`, never
`use Ash.Domain` and `use Boundary` side by side (each overwrites the other's
options). `boundary:` is required: write `[check: [in: false, out: false]]`
to opt out, so the opt-out is counted by `mix gatehouse.boundary_opt_outs`.

## Finding modules

To find modules by what they are, call `Lagrange.Discovery.modules/1` with a
literal: `modules(behaviour: MyApp.Listener)` or
`modules(exports: {:__routes__, 0})`. The test selection links the caller to
the modules it finds. It cannot follow a filter over `:code.all_loaded/0` or a
query built at run time, so a change to a module found that way may not select
the caller's tests.

## Configuration (`config :lagrange_resource`)

- `repo`: the platform repo.
- `tenant_source`: a module implementing `Lagrange.Scope.TenantSource`.
- `operator_access`: `operator_check`, `step_up_check`, `audit_change`,
  `house_work_validation`, `operator`.
- `Lagrange.Verification.Runtime`: `mode` (`:record` default, `:assert` in tests)
  and `recorder`.
- `effects_outbox`: a module implementing
  `Lagrange.Resource.Effects.Outbox`.
- `Lagrange.Resource.Invariants`: `sink`, the module an invariant reports to.
- `effects_check`: `external:` and `after_commit:`, the calls
  `mix effects.check` looks for.
- `funnel_store`: where `funnel` steps are written. Optional.
- `test_isolation`: the test kit's glue module (tests only).

## Sub-rules

- `lagrange_resource:tenant_isolation`: the three declarations, the policy
  spelling, `tenant_content`, `TenantOwned`.
- `lagrange_resource:scope`: building a scope, its errors, create-time
  ownership checks.
- `lagrange_resource:state_guard`: `RequireState` and the `StateGuard`
  verifier.
- `lagrange_resource:operator_access`: operator bypasses and step-up.
- `lagrange_resource:verification`: `outcomes`, `ensures`, `untested` and
  the runtime check.
- `lagrange_resource:effects`: declared side effects, the outbox and the
  test helpers.
- `lagrange_resource:observability`: `slo`, `funnel`, `edit_of_run`, spans
  and live feeds.
- `lagrange_resource:invariants`: declaring `invariants`, enforcement per
  tenant, the issue sink and reconciliation.
- `lagrange_resource:secrets`: declaring `secrets`, `reveal/2`, the key and
  its rotation.

<!-- dsl:start: written by `mix gatehouse.dsl_rules --write`; edit the extension's docs -->

## DSL reference

### `Lagrange.Resource`

`tenant_isolation`: States whether this resource's rows belong to one tenant, and is checked.

```elixir
tenant_isolation do
  isolated?(true)
end
```

```elixir
tenant_isolation do
  isolated?(false)
  reason("the skill catalog is platform data: one row set serves every tenant")
end
```

```elixir
tenant_isolation do
  isolated?(:by_check)
  reason("the row is the tenant: reads compare id with ^context(:tenant_id)")
end
```

`tenant_content`: States that this resource's rows are an organization's content: the column that holds the organization, and either that the offboarding removal deletes the rows, why they are kept, or that the product offboards them.

```elixir
tenant_content do
  key :tenant_id
end
```

```elixir
tenant_content do
  key :tenant_id
  from :run
  removed_with :run
end
```

```elixir
tenant_content do
  key :tenant_id
  kept "metering/FR-029: de-identified by finalize, kept for invoices and audits"
end
```

```elixir
tenant_content do
  key :tenant_id
  export false
  export_reason "a cache rebuilt from the exported rows"
end
```

```elixir
tenant_content do
  key :tenant_id
  offboarding :product
  offboarding_reason "the product's lifecycle participant removes and exports these rows"
end
```

`row_level_security`: Opts this resource out of the derived row-level security policy.

```elixir
row_level_security do
  derive?(false)
  reason("the product keeps its own tenant_isolation policy on tenant_id")
end
```

`observability`: The resource's objectives, funnel steps and run edits.

```elixir
observability do
  slo :publish, p95: 800, success: 0.99
  funnel :activation, step: :first_publish, on: :publish
end
```

`observability.slo`: An objective on the action it names.

```elixir
slo :publish, p95: 800, success: 0.99
```

`observability.funnel`: A funnel step reached when the action commits.

```elixir
funnel :activation, step: :first_publish, on: :publish
```

`observability.edit_of_run`: The action edits a run's output; its size is measured.

```elixir
edit_of_run :revise, run: :run_id, size: :edit_size
```

`record_reference`: References by role to records of the kinds a registry knows.

```elixir
record_reference do
  registry(MyApp.References)
  reference(:owner)
  kind_reference(:subject)
end
```

`record_reference.reference`: Adds `<role>_type` and `<role>_id` and an index over the pair.

```elixir
reference(:owner)
```

```elixir
reference(:target, id_type: :string)
```

`record_reference.kind_reference`: Adds `<role>_kind` alone.

```elixir
kind_reference(:subject)
```

### `Lagrange.Resource.Effects`

`effects`: Side effects of this resource's actions, run from the outbox.

```elixir
effects do
  effect :send_invitation,
    on: [:invite, :reissue],
    run: MyApp.Accounts.Effects.SendInvitation,
    retry: 5
end
```

`effects.effect`: One side effect of the actions `on:` names, recorded with their commit.

```elixir
effect :send_invitation, on: [:invite], run: MyApp.Effects.SendInvitation
```

### `Lagrange.Resource.Invariants`

`invariants`: The business rules this resource's actions keep, and its action laws.

```elixir
invariants do
  invariant :never_overdrawn,
    holds: expr(credits_left >= 0),
    after: [:draw],
    enforce: :refuse,
    explain: "This grant has no credits left."

  idempotent :post
end
```

`invariants.invariant`: A condition every row of `on` holds, and the actions that can break it.

```elixir
invariant :never_overdrawn,
  holds: expr(credits_left >= 0),
  after: [:draw],
  enforce: :refuse,
  explain: "This grant has no credits left."
```

`invariants.idempotent`: Running the action twice on a row leaves the row running it once leaves.

```elixir
idempotent :post
```

`invariants.inverse`: Running `of` and then this action returns `measure` to its value before `of`.

```elixir
inverse :reverse, of: :post, measure: expr(balance)
```

### `Lagrange.Resource.OperatorAccess`

`operator_access`: How operators reach this resource.

```elixir
operator_access do
  sensitive_actions [:suspend, :offboard]
end
```

### `Lagrange.Resource.Secrets`

`secrets`: Attributes this resource keeps encrypted at rest.

```elixir
secrets do
  secret :api_key
  secret :settings
end
```

`secrets.secret`: An attribute kept encrypted at rest and revealed only by platform code.

```elixir
secret :api_key
```

### `Lagrange.Resource.TenantOwned`

### `Lagrange.Resource.Verification`

`verification`: Declared outcomes, preconditions, postconditions, untested reasons, named states, transitions, golden forms and laws of order and conservation.

```elixir
verification do
  outcomes :withdraw, [:ok, {:invalid, :amount}]
  requires :withdraw, {Ledger.Checks, :period_open?}
  ensures :withdraw, {Ledger.Checks, :balance_dropped?}
  untested :refund, "exercised only through the billing provider's sandbox"
end
```

`verification.outcomes`: The paths `action` can take, each covered by an example.

```elixir
outcomes :withdraw, [:ok, {:invalid, :amount}]
```

`verification.ensures`: A check that holds after `action` succeeds: `fun(result, changeset)` on create, update and destroy, `fun(result, query_or_input)` on read and generic actions.

```elixir
ensures :withdraw, {Ledger.Checks, :balance_dropped?}
```

`verification.requires`: A check that holds before `action` runs: `fun(input, record)`, where `record` is the record before the write on update and destroy and `nil` otherwise.

```elixir
requires :post, {Ledger.Checks, :period_open?}
```

`verification.untested`: Why `action` has no examples; counted against `untested.ceiling`.

```elixir
untested :refund, "exercised only through the billing provider's sandbox"
```

`verification.state`: A row state examples build by name.

```elixir
state :pending_custom, kind: :custom, status: :pending
```

`verification.transition`: The values of `attribute` `action` may start from; every other value is refused.

```elixir
transition :expire_unverified, from: [:pending]
```

`verification.golden`: A printed form of this resource, rendered from a named state and compared with the committed `test/golden/<Resource>.<name>.form`.

```elixir
golden :invoice, render: {Sales.Forms, :invoice}, state: :issued, volatile: [:printed_at]
```

`verification.commutes`: Independent documents of these actions, run in either order from one state, leave the same state.

```elixir
commutes [:post, :void]
```

`verification.conserves`: The sum of `measure` over the tenant's rows is unchanged by the actions `over`.

```elixir
conserves :quantity, over: [:transfer]
```

<!-- dsl:end -->
