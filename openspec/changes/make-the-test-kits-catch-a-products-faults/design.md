## Context

RESHER's experiment of 2026-11-06 (proposal, Why) ran ten of its tests and their kit rewrites against ten injected faults; the kit caught none. The kits were built against the platform's own fixtures, which declare the tenant isolation section, own their tables, sign in through the engine's test glue and draw only gate screens. A product differs on each point.

Facts read on `main` (c30956dd0):

- `LagrangeTestKit.TenantIsolation` selects resources with `Spark.Dsl.Extension.get_opt(resource, [:tenant_isolation], :isolated?, nil) == true`, finds tables with `SELECT DISTINCT tablename FROM pg_policies WHERE policyname = 'lagrange_tenant'`, and returns `%{checked: [], skipped: []}` without failing when nothing matched.
- `LagrangeTestKit.RowLevelSecurity.with_clause/4` refuses an exempt role, then runs `ALTER TABLE ... ENABLE ROW LEVEL SECURITY, FORCE` (or `NO FORCE` for the bypass half). Only the owner may run it.
- `Lagrange.Resource.RowLevelSecurity` names the setting `lagrange.tenant` and the policy `lagrange_tenant`; `Lagrange.Resource.Changes.SetTenantSetting` sets the setting from an action's tenant, so an action run for tenant B sets B whatever the test set before.
- `LagrangeTestKit.Seed.seed!/2` writes through `Ash.Seed.seed!/2`, which runs no action, so no change sets the tenant setting.
- `Lagrange.Examples.Routes.run/5` admits `conn.status == 200 or (conn.status in [301, 302, 303] and location != sign_in)`; a route whose path holds `:` gets no signed-in test; the signed-in test carries `@tag signed_in: role`, which the product's case must act on.
- `LagrangeWeb.Journey.Runner.run_state/2` gives every live run `Phoenix.ConnTest.build_conn()`; `apply_state(:actor, ...)` stores the actor; only the browser `visit` signs in, through `browser_case(state).sign_in(conn, state.tenant)`, and `state.tenant` comes only from `given run:`. `press` and `answer` select `[data-part='gate-action'][data-action='...']` and submit `#gate-<id>-form`. `selector/1` takes `{:action, _}`, `{:field, _}`, `{:option, _}`, `{:part, _}` or a CSS string.
- `lagrange_test_kit_web`'s `mix.exs` lists `lagrange_kernel`, `lagrange_billing`, `lagrange_storage` and `lagrange_web_kit` as `env: Mix.env(), only: :test, optional: true`; `lagrange_engine` lists the first three the same way. `lagrange_web_kit` and `lagrange_kernel` put `test/support` in `elixirc_paths(:test)`, and `lagrange_web.ex` reads `Application.compile_env!(:lagrange_web_kit, :endpoint)`.

## Goals / Non-Goals

Goals: each of RESHER's ten faults, rebuilt on a fixture, is caught by a kit call a product can write without glue; a kit proof that proved nothing fails. Non-goals are in the proposal.

## Decisions

### D1. Select by what Ash declares, and fail on an empty proof

A resource is proven when `Ash.Resource.Info.multitenancy_strategy/1` is `:attribute` or `:context`, or when it declares `isolated?(true)`. `resources:` replaces the domain walk. An empty `checked` list fails with the domains and the skip reasons, as `verification/FR-006` refuses any check that proves nothing. Alternative: keep the section as the only switch and ask products to add it. Rejected: it restates a fact Ash already declares (config.yaml, "the DSL wins"), and a product that forgets it is told nothing.

### D2. Tenantless reads beside the isolation proof

`assert_tenant_required/2` takes the same domains and options as `assert_isolated/2` and shares its selection. For each selected resource it runs every read action (`Ash.Generator.action_input/2` for arguments), `Ash.count/2`, `Ash.exists/2` and `Ash.get/3` on the primary read, all with no tenant, and expects `Ash.Error.Invalid.TenantRequired` in the error. A resource with `global? true` is listed, not failed. It needs no seeded row: success of any kind is the failure. Alternative: fold it into `assert_isolated/2`. Rejected: the two fail for different faults, and a product may need one without the other while its seeds are being fixed.

### D3. The product's policy and setting are declared once

`config :lagrange_test_kit, LagrangeTestKit.TenantIsolation, policy: ..., setting: ..., owner_role: ...`, read through the kit's config reader (the package-surface rule: `Application` env is read only there), with the same keys as per-call options. Defaults are `Lagrange.Resource.RowLevelSecurity.policy/0` and `setting/0`; the kit does not depend on `lagrange_resource` for them, so it holds the two strings and a test asserts they agree.

### D4. Three ways to row-level security, chosen per table before the proof

For each tenant table the kit reads `pg_class.relowner`, `relrowsecurity` and `relforcerowsecurity` and the run's role memberships:

1. The run's role owns the table: alter it inside the test's transaction, as today.
2. The product names `owner_role:` and the run's role may `SET LOCAL ROLE` to it: take it for the `ALTER TABLE`s, `RESET ROLE` for the proof. The alteration still rolls back with the test.
3. Otherwise the table must already be enabled and forced: alter nothing. The bypass half runs as the product's role runs, so it proves the action and the policy together.

A table in none of the three fails before any proof, naming it and the two remedies. In mode 3 a leak the policy would hide is not found; it is not a leak the person meets either, because the policy binds the product's role in production (proposal, Assumptions). Alternative: an owner connection outside the sandbox. Rejected: its `ALTER TABLE` would commit, lock every test's tables and outlive the test.

### D5. A tenant seed holds the setting for one write

`seed!/3` with `tenant:` force-sets the multitenancy attribute, then runs `SELECT set_config(setting, tenant, true)` and the `Ash.Seed` write in a savepoint (`repo.transaction/1` inside the sandbox), reading the previous value first and setting it back after. Without `tenant:` on a tenant resource whose table the run's role is bound on, it raises before writing. Alternative: let the product seed through its create actions. Rejected: `testing/FR-046` asks a screen test to seed the state it renders, not walk actions to it.

### D6. Routes: admitted means listed

`use Lagrange.Examples.Routes` gains `admitted: [paths]`, `only:`, `except:` and `records: [param: {Module, :function}]`, where the function takes a tenant and returns a record id. Signed-in examples call the sign-in option of `testing/FR-036`, `sign_in_as: {Module, :function}` taking a conn and a role and returning `{conn, tenant}`; while a product has not set it, the `signed_in:` tag is still emitted so existing cases keep working. A route that `records:` covers gets the signed-in visit in the returned tenant and the other-tenant visit of `verification/FR-060/S2`. A `use` that derives nothing raises `CompileError`. Alternative: admit any redirect within the app. Rejected: that is exactly the change-password fault.

### D7. Journeys: the actor signs in, and press reaches any control

`actor role` calls `sign_in_as` once and keeps the conn and tenant in the journey's state; `run_state/2` recycles that conn (`Phoenix.ConnTest.recycle/1`) instead of `build_conn/0`, and the browser `visit` signs in the same way. `press` takes a gate action atom as today, a CSS string, or `text: label`, which resolves to the one button or submit input whose text is the label (none or more than one fails naming the label). The pressed control's enclosing form is submitted with `fill`'s values; a control outside a form is clicked with `render_click/1`. `{:text, string}` joins `selector/1` through `has_element?/3`'s text filter. Alternative: leave product screens to `act`. Rejected: an `act` is a function the product writes, which is the glue this change removes.

### D8. The web kit's own suite deps stay out of a product

Task 4.1 first finds which declaration brings each package into a product (`mix deps.tree --only test` in the fixture product of `testing/FR-1088/S1`). The expected fix: the platform packages that only the kit's suite needs move to the suite's fixture project, a Mix project of its own under the kit's `test/`, and kit modules that need `lagrange_web_kit` or `lagrange_engine` compile only when that package is loaded (`Code.ensure_loaded?/1` at compile time), raising a `CompileError` naming the package when used without it. `test/support` leaves `elixirc_paths` when the package is not the project being built, which `take-test-code-out-of-lib` makes possible by moving shipped test code to `test_kit/` (`testing/FR-928`). Alternative: document the extra config. Rejected: 25 packages and three config keys for a product that uses none of them is the cost a person would feel first.

What 4.1 found in `packages/lagrange_test_kit_web/test/fixture_product/` (`MIX_ENV=test mix deps.tree`, then `mix compile`). None of the four packages is resolved: every declaration of them is `optional: true`, and Mix drops a dependency's optional deps. The compile fails because `lagrange_test_kit_web` and `lagrange_engine` are built with `env: Mix.env()`, so their `elixirc_paths(:test)` adds `test/support` (and the engine's `dev/fakes`), and that code names the packages' modules. A dependency's `config/` is not loaded, so the config the kit's own `config/config.exs` sets is absent too.

| Package | Declaration that names it | What the compile needs from it | Config its compile needs |
|---|---|---|---|
| `lagrange_kernel` | `lagrange_engine/mix.exs:88` and `lagrange_test_kit_web/mix.exs:56`, both `only: :test, optional: true` | Engine `test/support`: `use Lagrange.Outbox.Listener` (`fixtures/listener_flows.ex`, `fixtures/run_end_listeners.ex`), `import Lagrange.TestKit.Context` (`shared_helpers.ex`), `Lagrange.Platform.TestRepo`, itself from the kernel's `test/support` (`data_case.ex`, `promoted/derive_races.ex`); the kit's `test/support/fixture/product.ex` (`use Lagrange.Product`); this is the first compile error | `config :lagrange_kernel, :repo` (read by `lagrange_resource`'s `PlatformRepo` at compile time) and `config :lagrange_kernel, product:`, which the kit sets only for itself |
| `lagrange_billing` | `lagrange_engine/mix.exs:89` and `lagrange_test_kit_web/mix.exs:57`, both `only: :test, optional: true` | No module of it is named in the compiled paths; it is declared for the kit's and engine's own suites | None at compile time |
| `lagrange_storage` | `lagrange_engine/mix.exs:91` and `lagrange_test_kit_web/mix.exs:59`, both `only: :test, optional: true` | Engine `test/support/fixtures/start_flows.ex`: `input(:clip, Lagrange.Assets.Upload, ...)` | None required (`Lagrange.Assets.Asset` reads `compile_env(:lagrange_storage, ...)` with a default) |
| `lagrange_web_kit` | None on the fixture's path: neither the kit, the engine, `lagrange_test_kit` nor `lagrange_resource` declares it (only `lagrange_admin_kit` and `lagrange_hosting` do) | No code reference; the kit's `test_kit/lagrange/test_kit/journey.ex` and engine `lib` name `LagrangeWeb.Shell.*` in docs and strings only | `config :lagrange_web_kit, :endpoint` (`compile_env!` in `lagrange_web.ex`) if it is ever brought in |

`gatehouse` is resolved too, from `lagrange_test_kit_web/mix.exs` `{:gatehouse, only: :test}`, which the product's `env: Mix.env()` turns on.

## Enforcement

- Each scenario by its test in the contract, in the kit packages' own suites, on fixtures that name no product (`testing/FR-007`).
- The new public functions and options join the kit's surface list, and `package_surface` fails on a missing doc or example (`testing/FR-055`).
- `testing/FR-1088/S1` builds a separate Mix project; it is that test's subject, so it is the one spawn `testing/FR-052` allows.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `LagrangeTestKit.TenantIsolation` planning, seeding and verdicts | Reused; selection and the empty check change (D1), and D2 shares the selection. |
| `LagrangeTestKit.RowLevelSecurity.enforced/3` and `bypassing/3` | Reused for modes 1 and 2 (D4). |
| `Lagrange.Resource.RowLevelSecurity.setting/0` and `policy/0` | Defaults, mirrored (D3). |
| `Ash.Resource.Info.multitenancy_strategy/1`, `Ash.Error.Invalid.TenantRequired` | Reused (D1, D2). |
| `Ash.Seed`, `LagrangeTestKit.Seed.required/1` | Reused; the tenant wraps them (D5). |
| `Lagrange.Examples.Routes.plan/2` and `run/5` | Reused; options and the admitted check change (D6). |
| `LagrangeWeb.Journey.Runner` steps, `selector/1`, `browser_case.sign_in/2` | Reused; the actor, `press` and `selector/1` widen (D7). |
| The sign-in option of `testing/FR-036` | Reused as the one sign-in hook for routes and journeys. |
| `take-test-code-out-of-lib` (`testing/FR-928`) | The home for shipped test code that D8 builds on. |

## Risks / Trade-offs

- [Products' route suites turn red on the admitted check] -> the failure names the route and the redirect, and `admitted:` takes it in one line; the redirect may be the fault.
- [A suite calling `assert_isolated/2` over domains with nothing to prove turns red] -> the message names the domains; `resources:` or removing the call ends it.
- [Mode 3 misses an action leak the policy hides] -> accepted (D4); modes 1 and 2 still find it, and the result says which mode ran.
- [D8 reshapes the web kit's `mix.exs` while `take-test-code-out-of-lib` moves its files] -> this change depends on that one and lands after it.

## Migration Plan

No data. Lagrange first; products take it through `mix lagrange.upgrade`. A product adds `sign_in_as:` and its policy name to its test config, then drops its `signed_in:` tag handling. Rollback is a revert.

## Open Questions

None blocking. Whether mode 3 should also run the bypass half when the product grants its test role `BYPASSRLS` on a separate connection is left until a product asks.
