# lagrange_test_kit usage rules

## Which test to write

Climb the ladder one check at a time and stop at the first rung that fits
(`verification/FR-001`, `verification/FR-002`, `verification/FR-015`,
`verification/FR-1234`, `verification/FR-1236`). It is a rule per check, not
a priority between kinds of test.

1. **Derived.** What the kit can derive from a declaration is never
   written by hand: tenant isolation, the access matrix, constraint and
   identity refusals, read after write, state-machine sequences, laws. One line
   in a test file, its keys pinned in `test/derived.lock`
   (`verification/FR-1236`), as below (advisory: the reviewer judges which rung fits)

   ```elixir
   use Lagrange.Examples.Domain, domain: MyApp.Stock, derive: [:constraints, :identities, :read_back],
     lock: "test/derived.lock"
   use Lagrange.Examples.Matrix, domain: MyApp.Stock
   ```

   Change the resource's declaration (`verification`, `invariants`, policies),
   not a test.
2. **A declaration and a property.** Where nothing derives the behaviour, state it
   in the resource's `verification` section (`outcomes`, `ensures`), and prove it
   over drawn input, not over values you picked. A property of a companion draws
   through `inputs/1` and runs through `exercise/1`, under the tier's run count:

   ```elixir
   use Lagrange.Examples, for: {MyApp.Stock.Balance, :withdraw}

   property "a withdrawal within the balance succeeds" do
     check all input <- inputs(StreamData.map(StreamData.integer(1..10), &%{"qty" => &1})) do
       assert {:ok, _} = exercise(input)
     end
   end
   ```
3. **An example table.** Where a property does not fit (a requirement that states
   numbers), one row per case in a companion. A field `draw(generator)` turns its row
   into a property (`verification/FR-1246`). Inputs and expected values come from the
   spec or a person, never from reading the code, so a wrong number in the
   requirement is caught here and a derived suite cannot catch it, as below (advisory: where a number came from is not machine-checked)

   ```elixir
   use Lagrange.Examples, for: {MyApp.Stock.Balance, :withdraw}

   examples given: [row: {MyApp.Stock.Balance, %{balance: Decimal.new("10")}}], on: :row do
     :within_stock, [input: [qty: draw(decimal(min: 1, max: 10))]] -> :ok
     :over_stock, [input: [qty: Decimal.new("11")]] -> {:invalid, :qty}
   end
   ```

   One `example :name do ... end` carries a single path with `given`, `actor`,
   `input`, `expect` and `outcome`.
4. **A compact case.** Where a table does not fit (a path through several
   actions, a screen, an event), a test on the kit's case that carries the setup
   (sandbox, tenant, actor and scope from `@tag actor:` and `@tag tenant:`, fakes,
   clock): `use MyApp.DataCase, async: true` with `LagrangeTestKit.Refusals`,
   `freeze/1`, `listen/1`.
5. **Plain ExUnit** is the rare escape hatch. A file that uses it states why in its
   `# protects:` or `# guards:` header, in a sentence naming what rungs 1 to 4 could
   not state.

A derived suite checks the code against its own declaration, so it has no
independent oracle. A requirement that states numbers gets a rung 3 table
even when a derived suite covers its resource: the table is what catches a wrong
requirement.

## The kit's rules

- Reach for the kit's surface only: the entries of `LagrangeTestKit.surface/0`,
  tabled in the README, and the modules whose moduledoc is `tier: :public`
  (`Within`, `Load`, `Refusals` and the others named under "The kit's
  functions" below). A module of `tier: :internal` is not the surface, and the
  framework's `package_surface` step refuses a new call to one in a test. (check: package_surface)
- Use the product's case: `use MyApp.DataCase, async: true` built on
  `use LagrangeTestKit.DataCase, repo: MyApp.Repo`, and `ConnCase` on
  `use LagrangeTestKit.ConnCase, endpoint: ...`. Every test is `async: true`.
- A product's kit configuration sits in `config/test.exs`, not in a wrapper: `config :lagrange_test_kit,
  LagrangeTestKit, repos: [...], exunit: [...], derived: true` is read by `LagrangeTestKit.start/0`,
  the one line of `test/test_helper.exs`, and `config :lagrange_test_kit, LagrangeTestKit.DataCase,
  repo: MyApp.Repo, keep_tables: [...], import: [...]` (and `...ConnCase`, with `endpoint:`) is read by
  `use LagrangeTestKit.DataCase`; a `use` option wins over its config key and an unknown key fails the
  compile. `start/0` also mounts the derived suites of the app's `ash_domains` unless `derived: false`. A platform package under `packages/*` that turns them off, or drops a domain with `domains: [except: [...]]`, gives a `reason:` in the same config or `Ops.Gates.SourceRules.PlatformLaws` fails the diff (`testing/FR-1637`). (advisory: a config key is read by the kit, not checked in a product)
- A helper two test files call, or a body two test files repeat, belongs in the kit or a derived
  suite, not in `test/support`: run `mix lagrange_test_kit.fold` and move each row it lists. (check: mix lagrange_test_kit.fold)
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
- Database rows every test of a `LagrangeTestKit.DataCase` module reads are built once:
  `Fixtures.world(:name, repo: Repo, build: fun)` from `setup_all`; each test runs in a
  savepoint rolled back after it. (check: kit_usage_rules)
- A contribution to an extension point is proved with
  `ExtensionPointCase.assert_contribution(point:, contributor:, contribution:, read:)`
  (`platform/FR-267`). (check: kit_usage_rules)
- `TenantContent.assert_declared/0,1` fails naming each resource of the domains that holds
  tenant data without a `tenant_content` declaration. (check: kit_usage_rules)
- A product scans workspace file access with `WorkspaceIo.rules/1` over its `source_rules:`
  section (`sandbox/FR-1558`). (check: kit_usage_rules)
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
- A property that touches the database takes its count from the gate, `max_runs:
  Property.runs()`, and its deadline from its queries per case, `@tag timeout:
  Property.deadline(12)` (`LagrangeTestKit.Property`). `Property.runs(500, "why")` pins a
  count (`testing/FR-1474`, `testing/FR-1475`). (advisory: no step reads a property's count)
- Assert a refusal with `LagrangeTestKit.Refusals`: `assert_forbidden(result)` for a
  forbidden error or a page showing the refusal, `assert_invalid(result, field: :title)`
  for an invalid error on a field, with `text:` and `locale:` for its message
  (`testing/FR-1262`). Never match `{:error, _}` alone. (advisory: no source rule reads a bare error match)
- `mix lagrange_test_kit.hand_lines` checks the hand-written test lines per resource
  against `hand_lines.ceiling` (`testing/FR-1263`); `--write` lowers rows and adds a row
  for each new key, and never raises one. A row rises only when its line ends in
  `# change: <why>`. Replace a hand-written test with a derived suite instead of
  raising its row. (advisory: the product's gate runs the task, no Lagrange step reads the ceiling)
- `use LagrangeTestKit.Laws, domains: [...]` names each resource no kit's law covers as a
  skipped test whose reason lists the extensions no kit covers, and fails when no resource of
  the domains has a law; `LagrangeTestKit.Kit.uncovered/2` returns those extensions
  (`testing/FR-1641`). Cover the resource with a kit, do not leave the skip.

## The kit's functions

Each public function of the kit, by module, in one line each (`testing/FR-1567`).

- Start and tags: `LagrangeTestKit.on?/1` says whether this run includes a tag. (check: kit_usage_rules)
- `LagrangeTestKit.Config`: `Config.with_config/2` sets keys under an app for the calling
  process, `Config.without_config/2` makes keys read as unset, and `Config.on_exit/1` is
  `on_exit/1` that still sees the test's configuration. (check: kit_usage_rules)
- `LagrangeTestKit.Env`: `Env.with_env/1` declares OS variables for the calling test; `nil`
  reads as unset. (check: kit_usage_rules)
- `LagrangeTestKit.Events`: `Events.listen/1` attaches the test to a telemetry event; call it
  before the action. (check: kit_usage_rules)
- `use LagrangeTestKit.DataCase, repo: Repo`, or `scope: Product` to put `tenant`, `actor` and
  `scope` into each test's context from `@tag actor:` and `@tag tenant:`. Its helpers:
  `DataCase.errors_on/1` (a changeset's errors by field), `DataCase.setup_sandbox/2`,
  `DataCase.start_owner/1`, `DataCase.sweep!/1` and `DataCase.refute_tenant_schemas!/1`
  (fails the run on any `tenant_*` schema). (check: kit_usage_rules)
- `use LagrangeTestKit.ConnCase`: `ConnCase.as_owner/2` sends the conn with the owner area's
  password from the app's config. (check: kit_usage_rules)
- `LagrangeTestKit.Scope`, the scope a test runs in: `Scope.build/3` (a tenant and an actor
  kind; `:system` turns authorization off), `Scope.context/2` (the `tenant`, `actor` and
  `scope` of a test's tags) and `Scope.tenant_of/1`. (check: kit_usage_rules)
- `LagrangeTestKit.Refusals`: `Refusals.assert_forbidden/1` and `Refusals.assert_invalid/2`
  (an error on `field:`, with `text:` and `locale:`). (check: kit_usage_rules)
- `LagrangeTestKit.TenantIsolation`: `TenantIsolation.assert_isolated/1,2` and
  `TenantIsolation.assert_tenant_required/1,2`, as above. (check: kit_usage_rules)
- `LagrangeTestKit.Laws`: `Laws.assert_laws/1,2,3` runs every derived law of the domains
  through each kit that answers it and raises naming each kit that failed. (check: kit_usage_rules)
- `LagrangeTestKit.Kit`: `Kit.all/0` lists the loaded kits, `Kit.check/0,1` finds an
  extension no kit covers and a kit's missing part (laws, mutants, requirements, ceiling),
  and `Kit.uncovered/1,2` lists the extensions no kit covers. (check: kit_usage_rules)
- `LagrangeTestKit.Mutants`: `Mutants.prove/2` names each law of a kit that misses its mutant
  or fails its fixture. (check: kit_usage_rules)
- `LagrangeTestKit.HandLines`, the counts behind `mix lagrange_test_kit.hand_lines`:
  `HandLines.count/2`, `HandLines.escapes/1`, `HandLines.over/2`, `HandLines.raised/2` and
  `HandLines.write/2`. (check: kit_usage_rules)
- `LagrangeTestKit.Load`: `Load.factor/0` (the run's factor, 1 to 8) and `Load.line/0,1`
  (the factor and the load it came from, for the run's log). (check: kit_usage_rules)
- `LagrangeTestKit.Owner`, who a process runs as: `Owner.open/2`, `Owner.close/1`,
  `Owner.lookup/0`, `Owner.owner_of/1`, `Owner.chain/0`, `Owner.as/2` (run a function as
  another caller), `Owner.carry/0` and `Owner.adopt/1,2` (a process started outside the
  caller's tree runs as the caller), and `Owner.value/1,2`. (check: kit_usage_rules)
- `LagrangeTestKit.Queries`: `Queries.capture_queries/1,2` returns the SQL a function
  issued, `Queries.trace_queries/1,2` the result beside it; `Queries.written_here/0` is the SQL
  predicate true of a row this test's open transaction wrote, and `Queries.own_count/2,3`
  counts a table's rows by it, so another test's committed rows never count. (check: kit_usage_rules)
- `LagrangeTestKit.World`: `World.building/3` (a template's builder followed by the world),
  `World.digest/1` and `World.ensure!/2`. (check: kit_usage_rules)
- `LagrangeTestKit.Database`, the run's database: `Database.open/2,3`, `Database.close/1`,
  `Database.url_for/2,3`, `Database.roles/1`, `Database.grant/3`, `Database.mix_build/2,3`
  (a `build:` that runs mix), `Database.max_connections/0` and `Database.unavailable/0`;
  tenants whose transactions commit: `Database.committing_tenant/1,2`,
  `Database.committed/3`, `Database.delete_tenant!/2`, `Database.sweep_tenants!/1` (the
  tenants a killed run left, once before the first test) and `Database.tenant_table/0`
  (`tenant_table:` of `config :lagrange_test_kit, LagrangeTestKit.Database` names a
  product's own tenant table, default `"tenants"`); cleanup of dead runs:
  `Database.reap/1`, `Database.dead_run_databases/2`, `Database.stale_templates/3`,
  `Database.evict/2` (the templates to drop when the server's disk is short),
  `Database.remove_server/1` and `Database.server_state/1`; `Database.template_red/1` is the
  error of a failed template build, the migration named. (check: kit_usage_rules)
- `use LagrangeTestKit.Shares`, the shared units a test claims: `Shares.start_link/1`,
  `Shares.claim/1,2`, `Shares.claim_tags/1`, `Shares.capacities/0,1`, `Shares.free/0,1`
  and `Shares.override/2` (`LAGRANGE_TEST_SHARES`). (check: kit_usage_rules)
- `LagrangeTestKit.Tiers`: `Tiers.all/0,1` (every tier of the project), `Tiers.file/1` and
  `Tiers.project_file/1`. (check: kit_usage_rules)
- `LagrangeTestKit.Lanes`, the lanes a gate runs: `Lanes.gate/1,2`, `Lanes.tiers/1,2`,
  `Lanes.live/1`, `Lanes.inputs/2`, `Lanes.preflight/1,2`, `Lanes.off/1`,
  `Lanes.tagged?/2` and `Lanes.mounted_args/1` (the args that run only the derived suites the
  kit mounts in an app, or `nil` when it mounts none). (check: kit_usage_rules)
- The kit's source rules, listed in a product's `source_rules:`: `FormRecovery.rules/1`,
  `JourneyWaits.rules/1`, `PlatformReads.rules/1`, and `SmokeFiles.rules/1` with
  `SmokeFiles.check/2`. (check: kit_usage_rules)
