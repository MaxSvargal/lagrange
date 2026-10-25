# axonn_resource usage rules

The Ash resource kernel of an Axonn platform: every persisted resource
says whether it is tenant-isolated, reads and writes through a tenant
scope, and guards its state transitions. The checks run at compile time
and fail the build. `Axonn.Resource` declares and verifies and injects
nothing; a resource adopts its tenant plumbing by naming
`Axonn.Resource.TenantOwned`.

## Every resource

```elixir
use Ash.Resource,
  domain: MyApp.Catalog,
  data_layer: AshPostgres.DataLayer,
  authorizers: [Ash.Policy.Authorizer],
  extensions: [Axonn.Resource],
  fragments: [Axonn.Resource.PlatformRepo]

tenant_isolation do
  isolated?(true)
end

policies do
  policy always() do
    authorize_if expr(tenant_id == ^context(:tenant_id))
  end
end
```

- Adopt `Axonn.Resource` and declare `tenant_isolation`. There is no
  default: a resource with `tenant_id` or `owner_ref` and no declaration
  fails the build.
- Take the repo from the `Axonn.Resource.PlatformRepo` fragment; never set
  `repo` in a resource. Keep `data_layer: AshPostgres.DataLayer` on the
  resource itself.
- Call tenant-scoped actions with `scope: scope`, an `Axonn.Scope`. It
  carries the actor, the tenant and the `tenant_id` context the policies
  compare against; a hand-built `tenant:` or `context:` misses one of them.

## An L1 domain

An L1 domain declares `use Axonn.Domain, ash: [...], boundary: [...]`, never
`use Ash.Domain` and `use Boundary` side by side (each overwrites the other's
options). `boundary:` is required: write `[check: [in: false, out: false]]`
to opt out, so the opt-out is counted by `mix gatehouse.boundary_opt_outs`.

## Configuration (`config :axonn_resource`)

- `repo`: the platform repo.
- `tenant_source`: a module implementing `Axonn.Scope.TenantSource`.
- `operator_access`: `operator_check`, `step_up_check`, `audit_change`,
  `house_work_validation`, `operator`.
- `Axonn.Verification.Runtime`: `mode` (`:record` default, `:assert` in tests)
  and `recorder`.
- `effects_outbox`: a module implementing
  `Axonn.Resource.Effects.Outbox`.
- `effects_check`: `external:` and `after_commit:`, the calls
  `mix effects.check` looks for.
- `funnel_store`: where `funnel` steps are written. Optional.
- `test_isolation`: the test kit's glue module (tests only).

## Sub-rules

- `axonn_resource:tenant_isolation`: the three declarations, the policy
  spelling, `tenant_content`, `TenantOwned`.
- `axonn_resource:scope`: building a scope, its errors, create-time
  ownership checks.
- `axonn_resource:state_guard`: `RequireState` and the `StateGuard`
  verifier.
- `axonn_resource:operator_access`: operator bypasses and step-up.
- `axonn_resource:verification`: `outcomes`, `ensures`, `untested` and
  the runtime check.
- `axonn_resource:effects`: declared side effects, the outbox and the
  test helpers.
- `axonn_resource:observability`: `slo`, `funnel`, `edit_of_run`, spans
  and live feeds.
