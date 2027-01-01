# Changelog

## Unreleased

- `LagrangeTestKit.ObjectStore` connects its container to the network again when a daemon restart left it running with no port. Before this every run on that host went on with no object store and its asset tests failed with `econnrefused`.
- The kit's cases refuse a product whose `lagrange_resource` reads no test values, and name `config :lagrange_resource, test_kit: true` for `config/test.exs` (`testing/FR-056`). Affects: a product on `lagrange_resource` adds that line and recompiles the package.
- `LagrangeTestKit.Property` gives a property that touches the database its run count by gate, from `LAGRANGE_GATE`: 25 cases in precommit, 100 in prepush, 500 nightly, or a pinned count with a reason; `deadline/1,2` is its timeout from cases and queries, scaled by the host load (`testing/FR-1474`, `testing/FR-1475`).
- `LagrangeTestKit.start/1` preloads the modules of the started applications only; an application that is loaded and never started (credo, sbom) no longer holds its code in each test VM.
- Where Docker does not answer, the kit starts the installed PostgreSQL of the pinned image's major version, shared by the account's runs and stopped when idle (`testing/FR-12209`).
- A template build whose error names a lost database connection and no refusal of the server is built once more by the same run; a second loss ends the run with an error that names the seat (`testing/FR-12200`).
- `cleanup:` of `config :lagrange_test_kit, LagrangeTestKit.Database` names a superuser login and the statements for rows without a tenant column; `Database.delete_tenant!/2` then deletes past triggers, and `Database.sweep_tenants!/1` deletes a killed run's tenants once per shared test database (`testing/FR-2190`).
- `tenant_table:` of `config :lagrange_test_kit, LagrangeTestKit.Database` names the table of a product's tenant rows (default `"tenants"`); `Database.delete_tenant!/2` and the world sweep use it (`testing/FR-2190`).

- `use LagrangeTestKit.Laws` defines, for each resource no kit's law covers, one test skipped with a reason naming the resource and the extensions no kit lists, and one failing test instead when no resource of the domains has a law; `LagrangeTestKit.Kit.uncovered/2` is the set the kits check and the skip reason share (`testing/FR-1641`).
- `LagrangeTestKit.start/1` gives the run an `XDG_CONFIG_HOME` of its own, so no host profile, seats or hosts file of the machine under `~/.config` reaches a test.
- `mix lagrange_test_kit.inventory` lists each declaration fact the kits can hold with its checker, requirement and mutant, its `custom` reason, or no checker, and counts facts, covered and `custom` per resource; it fails on an uncovered fact only under `config :lagrange_test_kit, inventory: :gate` (`testing/FR-1268`).
- `LagrangeTestKit.Kit` is the behaviour of a DSL package's verification kit, found among loaded modules; `use LagrangeTestKit.Laws, domains: [...]` runs every covering kit's laws per resource under their subject keys, and `LagrangeTestKit.Kit.findings/2` names an extension no kit covers and a kit or law missing a part (`testing/FR-1267`).
- `LagrangeTestKit.objects_env/1` gives a suite that starts ExUnit itself the kit's object store as `LAGRANGE_OBJECTS_*` variables, with a bucket of the run's own removed after the suite (`testing/FR-1581`).
- The `use LagrangeTestKit.DataCase` surface row replaces the `sandbox` and `sync_no_reason` hygiene rules (`testing/FR-055`).
- `LagrangeTestKit.TenantIsolation.assert_isolated/2` takes `inputs:`, `{resource, action}` to the fields its generated input fixes, so a seed's deadline and a read's cutoff can be paired (`testing/FR-296/S6`).
- `LagrangeTestKit.TenantIsolation.assert_isolated/2` fails on a read that does not return its own tenant's row run for that tenant, naming `scope:` and `skip:` as the remedies; such a read was printed as skipped (`testing/FR-296/S6`).
- `assert_isolated/2` runs a read with each argument named after an attribute set to the seeded row's value, prints a read forbidden to the run's actor as skipped, and prints a read whose input is invalid as skipped with the error (`testing/FR-296`).
- `LagrangeTestKit.TenantIsolation.assert_isolated/2` proves a resource that declares Ash multitenancy as well as one that declares `isolated?(true)`, takes `resources:`, and fails when it checked no action (`testing/FR-296`). A product names its own policy, setting and owner role once under `config :lagrange_test_kit, LagrangeTestKit.TenantIsolation`; a role that owns no tenant table proves them under forced row-level security without altering them (`testing/FR-304`).
- `owner_role:` of the tenant isolation helper is the owner of the kit's `roles:` unless it names another, so a product says it once (`testing/FR-304`, `testing/FR-1182`).
- `LagrangeTestKit.TenantIsolation.assert_tenant_required/2` fails on a read of a tenant resource that answers with no tenant (`testing/FR-1086`).
- `LagrangeTestKit.Seed.seed!/3` with `tenant:` writes a tenant's row under row-level security; without it, a tenant row the run's role is bound on is refused, naming the option (`testing/FR-1087`).

- The shared test server's idle stop takes its minutes from `LAGRANGE_TEST_PG_IDLE_MINUTES`, 30 when unset; `0` keeps it up. A run with a server of its own claims a free pooled server of its size before it starts one, and at its end drops its databases and hands the server back with its templates; a pooled server idle for 30 minutes stops, and the account's pool keeps at most `LAGRANGE_TEST_SERVER_POOL` servers, 2 when unset (`testing/FR-1498`).
- `LagrangeTestKit.Load` scales a run's waits by the host load: the factor is load per logical CPU at the run's first read, from 1 to 8. `exunit/1` and `repo/1` scale the ExUnit and repo waits, `start/1` scales its ExUnit options and prints the factor when it is over 1, and the default waits of `Within.until/2`, `Owner.allow/3` and the watchdog follow it. Ceilings are kept (`testing/FR-1484`, `FR-1485`, `FR-1486`).
- `LagrangeTestKit.Owner` adopts a job's owner from `lagrange_owner`, no longer from `axonn_owner` (`platform/FR-274`).

- `LagrangeTestKit.start/1` takes `world: [product: P, domains: [...]]`: the template holds each tenant state of the product module with one member of each actor kind, built once per digest, read with `LagrangeTestKit.World.members/1`, and a write to a world tenant fails in the database (`testing/FR-1270`).
- `LagrangeTestKit.start/1` and `LagrangeTestKit.Database.open/3` take `roles: [owner: o, app: a]`, also from `config :lagrange_test_kit, LagrangeTestKit.Database`: the template is built as the owner, named from both roles, and each run connects as the app role (`testing/FR-1182`).
- `LagrangeTestKit.Database.grant/3` gives the app role read and write on every public table and sequence, now and as the owner creates more; `grants: {Module, :function}` in the kit's config replaces it, called with the superuser URL, the owner and the app role (`testing/FR-1182`).
- With two roles, `LagrangeTestKit.DataCase`'s cleanup truncates as the owner (`testing/FR-1182`).
- `LagrangeTestKit.TenantIsolation.assert_isolated/2` also enforces each checked resource's table that carries any policy, so an opted-out product's own barrier runs with row-level security on (`platform/FR-248`).
- `LagrangeTestKit.start/1` loads every module of the loaded applications before `ExUnit.start/1`, so no test waits on the code server for a first load under load.
- The committing tests' cleanup waits on a locked row without the repo's query deadline, bounded by the test's own timeout.
- The generic tier `:benchmark` holds a test that asserts a wall-clock bound; it is off unless `LAGRANGE_BENCHMARK=1`.
- The watchdog names what each open module is doing instead of what last started, so a finished test is no longer named as the hang (`testing/FR-922`).
- A whole `:exclusive` claim on a `{:machine, _}` share is refused and names the share: as the module loads under `use LagrangeTestKit.Shares` or a case template's default `using`, and at the claim for every other path. A numeric claim stands (`testing/FR-937`).
- `LagrangeTestKit.migration_paths/0` includes the standalone migration only for a product whose project resource is the standalone one, so a host product's suite no longer fails with 42P07 on `hosting_projects` (`testing/FR-920`).
- `LagrangeTestKit.start_platform/1` starts a product's suite from its definition (`testing/FR-920`), and `use LagrangeTestKit.DataCase, repo: {Module, :function}` resolves the repo at run time.
- `LagrangeTestKit.NetworkGuard` and `LagrangeTestKit.Watchdog` are the `guard:` and `watchdog:` of `start/1`; `req` is an optional dependency (`testing/FR-922`).
- Containers, labels and buckets say `lagrange`; old ones are still reaped, and old variables read until 2026-12-31 (`deployment/FR-121`).
- `LagrangeTestKit.ServicePin.read/2` merges the framework's `services.env`
  with the product's; a product file is optional (`deployment/FR-053`).

- `LagrangeTestKit.migration_paths/0` lists the migrations of each loaded
  Lagrange application, and the kernel's standalone host's when compiled,
  for a test helper's `migrations:` (`platform/FR-079`).
- `LagrangeTestKit.start/1`'s `objects:` fills the local test object store's
  connection from `OBJECTS_*` (`LAGRANGE_` or `AXONN_`), else Garage's
  development defaults, under what the config leaves out
  (`LagrangeTestKit.Bucket.connection/2`, `platform/FR-079`).

### Breaking

- `lagrange_test_kit/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- `services.env` keys are `LAGRANGE_<pin>`; `AXONN_<pin>` is read until
  2026-12-31 with one line naming the new key (`deployment/FR-099`).

- `assert_isolated/2` lists a resource whose create input cannot be
  generated as skipped, with the reason, instead of crashing on it
  (`testing/FR-296`).
- `LagrangeTestKit.TenantIsolation.assert_isolated/2` proves every resource
  of a product's domains that declares `isolated?(true)` across two tenants,
  failing on any read, update or destroy that reaches another tenant's row
  and printing what it skipped (`testing/FR-296`).
- `assert_isolated/2` runs with row-level security on every table carrying
  the `lagrange_tenant` policy in its resources' repos (`testing/FR-304`):
  each action must reach its own tenant's row with the policies binding the
  role, and a leak, through Ash or raw SQL, is still named with the role
  exempt. A suite with tenant tables calls it from a test that is not
  `async`.
