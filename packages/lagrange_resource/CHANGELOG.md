# Changelog

## Unreleased

- `Lagrange.Extension.contract_version/0`: the extension contract's `MAJOR.MINOR` version, `1.0`. A new extension point raises the minor, a removed or changed one the major with a `Breaking` entry naming it and an `Affects:` line. A deprecated point's shim warns once per boot (`platform/FR-269`).

- `Lagrange.Resource`, `Lagrange.Scope`, `Lagrange.Owner`, `Lagrange.Config`, `Lagrange.Domain`, the other top-level boundaries of the package and the test kit's `PoolSize` and `Source` have Boundary's checks on, no longer opted out (`platform/FR-144`). `Lagrange.Scope.Checks` is tagged `tier: :public`: resources' create-time checks read the parent's owner through it.
- `Lagrange.Resource.Verification.Info` is tagged `tier: :public`: the engine's test kit reads a resource's declared outcomes and untested actions through it (`verification/FR-002`).
- `Lagrange.Domain` hands `boundary:` to `use Lagrange.Boundary`, so a domain with Boundary's checks on exports the modules tagged `tier: :public` or `tier: :extension` (`platform/FR-144`). Depends on `lagrange_boundary` at compile time.
- `Lagrange.Resource.Test.Transitions` ships in `test_kit/` with `tier: :public`, so a product's test build reaches it, and it is in no release (`testing/FR-1012`).
- `Lagrange.Resource.Test.Isolation` ships in `test_kit/` with `tier: :extension`, so a product's test build reaches it, and it is in no release (`testing/FR-1467`).
- `Lagrange.Resource.Invariants`: an `invariants do invariant :never_overdrawn, holds: expr(credits_left >= 0), after: [:draw], enforce: :refuse, explain: "..." end` section declares a rule rows keep, checked on the rows an action touched before its transaction commits (`platform/FR-127`). `enforce` is `:refuse`, `:report`, `:off` or a `{Module, :fun}` per tenant; a report goes after the commit to the module `config :lagrange_resource, Lagrange.Resource.Invariants, sink:` names (`platform/FR-128`). `Lagrange.Resource.Invariants.Reconcile.run/2` hands the sink every broken row (`platform/FR-219`). See `lagrange_resource:invariants`.
- `Lagrange.Resource.Secrets`: a `secrets do secret :api_key end` section keeps a `:string` or `:map` attribute encrypted at rest under `LAGRANGE_SECRET_KEY` (AES-256-GCM, bound to its resource and column), never returned by an action; platform code reads it with `reveal/2` or `reveal!/2`, each emitting `[:lagrange, :secret, :reveal]` without the value (`platform/FR-279`, `FR-281`, `FR-283`). `mix lagrange.secrets.reencrypt` and `Lagrange.Resource.Secrets.Reencrypt` rewrite every declared secret from `LAGRANGE_SECRET_PREVIOUS_KEY` to the current key, leaving and naming a value neither opens (`platform/FR-282`). See `lagrange_resource:secrets`.
- `Lagrange.Scope.for_tenant/2`, `from_conn/2`, `from_session/2` and `from_job_args/2` take `access: :read | :write`, `:write` by default. With `:read` a suspended tenant gets a read-only scope, and `Lagrange.Resource` refuses every create, update or destroy under it with `Lagrange.Scope.ReadOnly`, naming the tenant and its state (`platform/FR-246`).
- `Lagrange.Resource` gains a `row_level_security` section: `derive?(false)` with a `reason` opts a resource out of the derived tenant policy and its tenant setting. `config :lagrange_resource, tenant_policy_from_multitenancy: false` opts out every resource whose policy would come from its attribute multitenancy alone (`platform/FR-248`).
- The derived tenant policy is created `AS RESTRICTIVE`, beside a permissive `lagrange_tenant_base` policy that admits only where no other permissive policy is on the table: it can only narrow a product's own policy (`platform/FR-248`). `Lagrange.Resource.RowLevelSecurity` gains `base_statements/1`, `base_policy/0`, `base_statement/0` and `policies/0`. A table that took the old policy gets one migration from its next `mix ash.codegen`; mark it `@contraction true`.
- `Lagrange.Extension.tenant_content/0` is gone: the resources' `tenant_content` sections are the one list. `Lagrange.Extension.suite/0` names a suite's fakes, and a `config_keys/0` option takes `variable:`, `required_in:`, `not_in:`, `parse:` and `former:` (`platform/FR-087`).
- `Lagrange.Env.renamed/2` reads a `LAGRANGE_` name before its `AXONN_` name until 2026-12-31 (`deployment/FR-121`).
- `Lagrange.Config.product_slug/0`: `product_name/0` as a host path segment.

### Breaking

- `Lagrange.Resource.Effects.Outbox.recorded?/2` is now `recorded?/3`,
  taking the tenant the effect ran under, `nil` for a platform effect.
  `Effects.Testing.assert_effect/3` and `refute_effect/3` take `tenant:`
  (`platform/FR-140`).
- `lagrange_resource/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- `Lagrange.Extension.tenant_content/0` is gone. `Lagrange.Env.renamed/1` and `renamed/2` are gone, since a row's `former:` holds an old name.
- `Lagrange.Extension` gains two optional callbacks: `boot/0`, run once the
  boot checks pass, and `running/0`, the run ids a drain waits for.
  `children/1` is given `oban:`, the product's Oban config. A package lists
  its extensions under its application env `lagrange_extensions:`.
- `Lagrange.Config.product_app/0` and `product_name/0` read
  `config :lagrange_kernel`. `fetch_env!/2` raises
  `"<key> under <app> is not set"`.

- Removed, as nothing in Lagrange or its products calls them:
  `Lagrange.Resource.Objectives.edits/1` and
  `Lagrange.Resource.Verification.Info.ensures/1`.

### Deprecated

- `Lagrange.Config.fetch_env/2` reads a `:lagrange_kernel` key under
  `:lagrange_platform` when it is unset, until 2026-12-31.
