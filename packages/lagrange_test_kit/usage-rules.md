# lagrange_test_kit usage rules

- Reach for the kit's surface only: the entries in `LagrangeTestKit.surface/0`,
  tabled in the README. Any other `LagrangeTestKit.*` function is internal, and
  the framework's `package_surface` step refuses a new call to one in a test.
- Use the product's case: `use MyApp.DataCase, async: true` built on
  `use LagrangeTestKit.DataCase, repo: MyApp.Repo`, and `ConnCase` on
  `use LagrangeTestKit.ConnCase, endpoint: ...`. Every test is `async: true`.
- Configuration: `with_config(app, key: value)` or the `config:` tag, never
  `Application.put_env`. Lib code reads it through `LagrangeApp.Config.get_env/3`.
  A process the application started reads it once the test lends itself to it:
  `LagrangeTestKit.Owner.allow(MyApp.Worker)`, which also allows it on the
  test's sandbox connections, until the test exits. (check: put_env)
- OS variables: `with_env(%{"NAME" => "value"})` or the `env:` tag, never
  `System.put_env`. Lib code reads them through `LagrangeApp.Env.get/2`. (check: os_env)
- Time: `freeze/1` and `advance/1`, never `Process.sleep` or
  `DateTime.add(DateTime.utc_now(), ...)`. Lib code reads `LagrangeApp.Clock.now/0`. (check: sleep, wall_clock)
- Waiting: `listen/1` before the action, then `assert_event/2` or
  `refute_event/2` on the telemetry event the code emits. Never poll.
  For a state that emits no event, `Within.until(fn -> state() end, label: "...")`
  waits with a deadline and fails naming the label and the last value. (check: polls)
- A heavy tier opens one container per module: `Converged.open(spec, turn: turn)`
  in `setup_all` brings it up, converges it once and puts `converged:` and the
  turn's `waited_ms` in the context; each test calls
  `Converged.check(converged, name, args)`, and `down` runs after the last test.
- Ports: name each port's behaviour in `config :lagrange_test_kit, ports: [...]`,
  read it through `LagrangeApp.Port.impl/2`, and fake it with `stub_port/2`
  (a module) or `expect_port/3` (a function and a call count, checked when
  the test ends).
- An expensive fixture is built once per module: `Fixtures.once(:name, build: fun,
  teardown: fun)` in `setup_all`; tests read it and never write to it. (advisory: a test writing to a shared fixture is not scanned)
- Rows: `seed!(Resource, attrs)` writes a row through `Ash.Seed` with a sample
  for every required attribute; walk an action only when it is under test.
  `Seed.seed!/3` with `tenant: id` writes a tenant row as that tenant, under
  row-level security too. Without `tenant:`, a tenant resource whose table's
  row-level security binds the run's role raises before writing.
- Tenant isolation: one test calls `assert_isolated(domains)`, which proves
  every resource declaring Ash multitenancy or `isolated?(true)` across two
  tenants: each read, update and destroy reaches a tenant A row for A and
  never for B. Pass `tenants:`, `scope:` (the action options for a tenant),
  `skip: [{Resource, "reason"}]` when the defaults cannot seed a row, and
  `resources: [Resource]` to prove those instead. A run that checks nothing
  fails. It turns row-level security on for every tenant table of its repos, so call
  it from an `async: false` test; an `async: true` one is refused. (advisory: the kit's own run raises on a run that checks nothing)
- A product whose policy or tenant setting has another name, or whose tables
  another role owns, says so once: `config :lagrange_test_kit,
  LagrangeTestKit.TenantIsolation, policy: "...", setting: "...", owner_role:
  "..."`; `owner_role:` is the owner of the kit's `roles:` unless it names
  another. With neither ownership nor `owner_role:`, each tenant table must
  already have row-level security enabled and forced.
- Reads without a tenant: one test calls `assert_tenant_required(domains)`,
  which runs every read action, a count, an existence check and a get with no
  tenant; each must be refused for the missing tenant. A `global? true`
  resource is listed instead. Takes `resources:` and `skip:`.
- Row-level security: `LagrangeTestKit.RowLevelSecurity.enforced/3` runs a
  body with the policies on the given tables binding the run's role, and
  `RowLevelSecurity.bypassing/3` with that role exempt, as the system role
  is. Call either from an `async: false` test; an `async: true` one is refused.
- The template a run builds from a set of files and a role is named by
  `LagrangeTestKit.Database.template_name/3`.
- `world: [product: P, domains: [...]]` of `LagrangeTestKit.start/1` builds the
  product module's world into that template once; `LagrangeTestKit.World.members/1`
  reads it, and a write to one of its tenants fails in the database.
- A product with an owner role and a narrower application role passes
  `roles: [owner: o, app: a]` to `LagrangeTestKit.start/1` or
  `LagrangeTestKit.Database.open/3`, or sets it in
  `config :lagrange_test_kit, LagrangeTestKit.Database`: migrations run as the
  owner, the suite connects as the app role and cleanup runs as the owner
  (`testing/FR-1182`). `grants: {Module, :function}` replaces the default
  grants to the app role; the function takes the template's URL and the two
  role names. `role:` alone keeps one role for both.
- The PostgreSQL image a run starts: `LagrangeTestKit.Database.image/3` reads
  `LAGRANGE_POSTGRES_IMAGE`, then the product's `services.env`, then the
  framework's pin (`deployment/FR-053`).
- An object store: `objects: {app, key}` in `start/1`, or, in a suite that starts ExUnit
  itself, `LagrangeTestKit.objects_env(System.get_env())` once after `ExUnit.start/1`. It
  returns the `LAGRANGE_OBJECTS_*` variables with a bucket of the run's own, which the kit
  removes after the suite (`testing/FR-1581`). A product's test never calls
  `LagrangeTestKit.ObjectStore` or `LagrangeTestKit.Bucket`, which are internal. (check: package_surface)
- A flaky test: `@tag quarantine: {"owner", ~D[YYYY-MM-DD]}`, never a retry
  or a deleted test. (check: quarantine)
- A product's `test/test_helper.exs` calls `LagrangeTestKit.start_platform/1` under
  the mix alias `test: "test --no-start"`. A package with no product calls
  `LagrangeTestKit.start/1`. Both replace `ExUnit.start/1` and name the suite's tiers
  with `tiers:`.
- `guard: LagrangeTestKit.NetworkGuard` runs `NetworkGuard.install/1`: a Req
  request leaving the run is refused, and `LAGRANGE_NETWORK_GUARD=record` lists
  it instead. `watchdog: LagrangeTestKit.Watchdog` halts a silent run and
  `Watchdog.after_suite/1` reads its timing (`testing/FR-922`).
- The framework's migrations come from `LagrangeTestKit.migration_paths/0`,
  never a package's directory by path: `migrations:
  LagrangeTestKit.migration_paths() ++ [own]` (`platform/FR-079`). (advisory: no step reads a package migration path)
- A wait follows the host load: `LagrangeTestKit.Load.exunit/1` scales the
  `ExUnit.start/1` options a suite gives (`timeout`, `assert_receive_timeout`),
  `LagrangeTestKit.Load.repo/1` the test repo's waits (`timeout`,
  `queue_target`, `queue_interval`, `connect_timeout`, `ownership_timeout`) in
  the test block of `config/runtime.exs`, and `LagrangeTestKit.Load.scale/1` one
  wait of a test's own. The factor is load per CPU from 1 to 8, read once per
  run. A budget a requirement states is not a wait: never scale it (`testing/FR-1484` to `FR-1486`). (advisory: scaling a stated budget is left to review)
- Assert a refusal with `LagrangeTestKit.Refusals`: `assert_forbidden(result)` for a
  forbidden error or a page showing the refusal, `assert_invalid(result, field: :title)`
  for an invalid error on a field, with `text:` and `locale:` for its message
  (`testing/FR-1262`). Never match `{:error, _}` alone. (advisory: no source rule reads a bare error match)
- `mix lagrange_test_kit.hand_lines` checks the hand-written test lines per resource
  against `hand_lines.ceiling`; `--write` only lowers rows (`testing/FR-1263`). Replace a
  hand-written test with a derived suite instead of raising its row.
- `use LagrangeTestKit.Laws, domains: [...]` names each resource no kit's law covers as a
  skipped test whose reason lists the extensions no kit covers, and fails when no resource of
  the domains has a law; `LagrangeTestKit.Kit.uncovered/2` returns those extensions
  (`testing/FR-1641`). Cover the resource with a kit, do not leave the skip.
