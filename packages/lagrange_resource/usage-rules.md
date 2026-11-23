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
