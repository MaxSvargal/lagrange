## Why

A product that replaces its own tests with the platform's test kits must lose no catches. RESHER tried it (MEASURED 2026-11-06, Lagrange pinned at c30956dd0): ten of its tests were rewritten on `lagrange_test_kit` and `lagrange_test_kit_web` (five declaration-rule tests, three tenant-isolation tests, a sign-in redirect test and a LiveView sessions-screen test), and both versions ran against ten injected faults. The originals caught 10 of 10. The kit versions caught 0 of 10, and 5 of the 10 could not be written at all.

- **The isolation helper proves nothing on a product's resources.** `LagrangeTestKit.TenantIsolation.assert_isolated/2` selects only resources that declare `tenant_isolation isolated?(true)`. RESHER's resources declare Ash attribute multitenancy without that section, so the helper returned `%{checked: [], skipped: []}` and passed. It finds tenant tables by the fixed policy name `lagrange_tenant`, while RESHER's policy is `tenant_isolation`. Nothing checks that a read without a tenant is an error.
- **The row-level security helper needs table ownership.** `LagrangeTestKit.RowLevelSecurity.enforced/3` runs `ALTER TABLE`, which fails with `42501 must be owner of table` when tests connect as the product's application role (`resher_app`) and another role owns the tables (`resher_owner`), as it does in production.
- **The seed helper cannot write a tenant row under row-level security.** `LagrangeTestKit.Seed.seed!/2` sets no tenant for the write, so the policy's check refuses it (`42501 new row violates row-level security policy`).
- **The derived routes suite counts a wrong redirect as a pass.** `Lagrange.Examples.Routes` admits a signed-in visit on 200 or on any redirect but to sign-in. A fault that redirected every signed-in user to the change-password page made the suite greener: 35 failures became 20. With no `only:` or `except:`, a clean run for a member role failed 35 of 84 examples on test-only routes and on screens the role may not open. A route with a path parameter gets no signed-in example. The product's case had to learn a `signed_in:` tag (27 lines of glue).
- **A journey cannot drive a product's own screen.** In live mode each visit builds a fresh conn and drops the signed-in one; `actor` is only recorded; sign-in exists only in browser mode after `given run:`, which takes engine pipelines only; `press` clicks only gate buttons (`[data-part='gate-action']`), and `expect shows:` takes no text.
- **Wiring the web kit into a product pulls the platform's test closure.** It needed `env: :test` and brought `lagrange_kernel`, `lagrange_storage`, `lagrange_billing` and `lagrange_web_kit` (about 25 extra hex packages), plus `config :lagrange_web_kit, endpoint:`, `:pane_markers` and `:backpex` only to compile, because the dependencies compile their `test/support` in the test env.

## What Changes

- **Prove every tenant-scoped resource.** The isolation helper selects resources by Ash multitenancy as well as by the tenant isolation section, takes an explicit resource list, and fails when it checked no action (`testing/FR-296`).
- **Prove reads without a tenant are refused.** A new helper runs every read action, a count, an existence check and a get with no tenant, and fails on any that answers (`testing/FR-1086`).
- **Work with the product's own policy and roles.** The product declares its policy name and tenant setting once. When the run's role does not own the tenant tables, the helper alters nothing, requires row-level security already forced, and fails naming a table that is neither owned nor forced (`testing/FR-304`).
- **Seed a tenant's row.** `seed!/3` takes `tenant:` and writes the row with the product's tenant setting held for that write only (`testing/FR-1087`).
- **Admit only what the product lists.** A signed-in route example passes on 200 or on a redirect the `use` lists; `only:` and `except:` filter routes; a route with a path parameter gets its signed-in and other-tenant examples from a record maker the product names; the kit signs in through the product's one sign-in option (`verification/FR-060`).
- **Let a journey drive a product's screen.** `actor` signs every visit in, live or in a browser; `press` takes a selector or a button's text; `expect shows:` and `hides:` take text (`verification/FR-034`).
- **Compile the web kit with only what the product uses** (`testing/FR-1088`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-296` and `testing/FR-304` extended; `testing/FR-1086`, `testing/FR-1087` and `testing/FR-1088` added.
- `verification`: `verification/FR-060` and `verification/FR-034` extended.

## Impact

- `lagrange_test_kit`: `LagrangeTestKit.TenantIsolation`, `LagrangeTestKit.RowLevelSecurity`, `LagrangeTestKit.Seed`, its config reader, its surface list (`testing/FR-055`), README and usage rules.
- `lagrange_test_kit_web`: `Lagrange.Examples.Routes`, `LagrangeWeb.Journey` and its runner, `mix.exs`, README and usage rules.
- `lagrange_engine`: its `mix.exs`, if task 4.1 finds it is what pulls the platform packages into a product.
- Products: a route suite that relied on a stray redirect being admitted fails until the redirect is listed; a tenant isolation call over domains with no tenant-scoped resource fails until it names resources. Both are the faults this change exists to surface. `use Lagrange.Examples.Routes` keeps its options; `signed_in:` tags keep working while a product moves to the sign-in option.

## Non-Goals

- Declaration-rule tests (RESHER's five). A rule decidable from one module's declaration is a compile-time verifier (`testing/FR-084`), and derived kits that ship with the DSL packages are `ship-conformance-kits-with-dsl-packages`; this change adds no law kit or declaration suite.
- `LagrangeWeb.Surface.Test` for a product's own screens. Its suites derive from the declarations a generic renderer draws (`verification/FR-029`); a hand-written product screen has none, and a product screen declared as a screen is `derive-screens-from-declarations`. A product's own screen is tested by a journey, which this change makes possible.
- Per-role refusal examples in the routes suite. A route a role may not open is left out with `except:`; refusals are derived from declarations by `verification/FR-013`.
- New `given` keys for a product's own state. A journey takes the product's state from its test's setup and its sign-in option.
- Changing the browser placement of journey acts (`verification/FR-062`) or the smoke ceiling.

## Assumptions

- RESHER's ten faults are the acceptance bar: each scenario's oracle in `tasks.md` is one of them, rebuilt on a fixture product in the kit's own test support, which names no product (`testing/FR-007`).
- Where the run's role does not own the tables and row-level security is forced, the policy binds the product's role in production as well, so the proof of the action and the policy together is the isolation the person gets.
- The sign-in option is the one `testing/FR-036` already asks a product to pass once; this change makes the routes suite and the journey runner read it.

## Consumers

- Generated apps: `packages/lagrange_gen/usage-rules.md` tells every generated app to prove its tenants with one `assert_isolated/2`, which passes over any resource that declares Ash multitenancy without the tenant isolation section.
- RESHER: needs every item. It connects as a non-owner role, names its own policy, uses attribute multitenancy, and has its own screens and sign-in.
- Axonn: runs the derived routes suite and journeys, and gains the stricter admitted check and `press` by selector.

Cost: three helper changes, one new helper, two web kit modules and one `mix.exs`.
Escape hatch: `resources:` and `only:` narrow a proof to what a product can state; a product keeps its own test beside the kit's until the kit's catches it.
