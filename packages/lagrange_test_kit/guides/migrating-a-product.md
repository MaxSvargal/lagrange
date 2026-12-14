# Moving a product's tests onto the kit

A product that grew its own test support (a Phoenix-generated `MyApp.DataCase`
and `MyAppWeb.ConnCase`, an `Application.put_env` helper, a seed helper over
`Ash.Seed`, a shared tenant isolation macro) moves onto `lagrange_test_kit` one
surface at a time. Each section below names the old form, the kit's form and
one worked example, before and after. The surfaces are independent: move them
in any order, and keep both forms side by side while a surface moves.

The examples use `MyApp`; RESHER's names are in the table at the end.

## 0. Before the first surface

1. Depend on the kit and turn on the readers' test switch (see `README.md`):

   ```elixir
   # mix.exs
   {:lagrange_test_kit, "~> 0.1", only: :test}

   # config/test.exs
   config :lagrange_app, test_kit: true
   config :lagrange_test_kit, ports: [mailer: MyApp.Mailer]
   ```

2. Start the suite through the kit. The `test` alias passes `--no-start`, so
   the application is still down when the helper runs:

   ```elixir
   # mix.exs aliases
   test: "test --no-start"

   # test/test_helper.exs
   LagrangeTestKit.start()
   ```

   and put what the helper used to pass, and what the cases took as options, in the config:

   ```elixir
   # config/test.exs
   config :lagrange_test_kit, LagrangeTestKit,
     repos: [MyApp.Repo],
     exunit: [exclude: [:browser]]

   config :lagrange_test_kit, LagrangeTestKit.DataCase,
     repo: MyApp.Repo,
     keep_tables: ["schema_migrations"],
     import: [Ecto.Query]

   config :lagrange_test_kit, LagrangeTestKit.ConnCase, endpoint: MyAppWeb.Endpoint
   ```

   `start/0` removes the `GIT_*` variables of a git hook, sizes `max_cases` from the first repo's
   pool, starts the shares of `test/shares.exs`, makes the Mox mock of each port and mounts the
   derived suites of the app's `ash_domains` (`derived: false` mounts none). A `use` option still
   wins over its config key, so a module that needs another repo says so. No wrapper helper or
   case of the product is needed for these.

3. Name the tags that carry scenario ids, so `LagrangeTestKit.ScenarioReport`
   reads the product's own tag (`testing/FR-1536`). A product that tags tests
   `@tag criterion: "billing/FR-012/S1"` lists both:

   ```elixir
   # .gatehouse.exs
   tests: [
     scenario_tags: [:scenario, :criterion],
     scenario_results: "_build/test/scenario_results.json"
   ]
   ```

   A list value counts as one id per element. With `scenario_results:` each
   run merges its worst result per scenario into the file and keeps the
   entries it did not run, so a coverage view reads one file after partial
   and parallel runs. The tags themselves do not change.

## 1. The data case

Old: a `MyApp.DataCase` that starts a sandbox owner, shared when the module is
not async, and imports helpers.

```elixir
defmodule MyApp.DataCase do
  use ExUnit.CaseTemplate

  using do
    quote do
      alias MyApp.Repo
      import Ecto.Query
      import MyApp.DataCase
    end
  end

  setup tags do
    pid = Ecto.Adapters.SQL.Sandbox.start_owner!(MyApp.Repo, shared: not tags[:async])
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(pid) end)
    :ok
  end
end
```

New: the case keeps its name, so no test file changes; its body becomes the
kit's case.

```elixir
defmodule MyApp.DataCase do
  use LagrangeTestKit.DataCase, repo: MyApp.Repo
end
```

What changes for a test:

- A module that passes no `async:` runs async. One that must not says
  `use MyApp.DataCase, async: false, reason: "..."`.
- The kit imports `with_config/2`, `with_env/1`, `freeze/0,1`, `advance/1`,
  the event assertions, `stub_port/2`, `expect_port/3` and `seed!/1,2,3`.
  A product helper the old case imported (`errors_on/1`) moves to a module
  the case keeps with its own `using` block and `imports: false`, or to the
  test that uses it.
- The sandbox is taken on the first query, not in `setup`; a test that runs
  no query opens no connection.

Worked example (a test that did not change):

```elixir
defmodule MyApp.NotesTest do
  use MyApp.DataCase

  test "a note keeps its title" do
    note = seed!(MyApp.Notes.Note, title: "Pinned")
    assert MyApp.Repo.get!(MyApp.Notes.Note, note.id).title == "Pinned"
  end
end
```

## 2. The conn case and sign-in

Old: a `MyAppWeb.ConnCase` with its own sandbox setup and a `sign_in/2` that
writes the product's session into the conn.

```elixir
setup tags do
  MyApp.DataCase.setup_sandbox(tags)
  {:ok, conn: Phoenix.ConnTest.build_conn()}
end

def sign_in(conn, user), do: Phoenix.ConnTest.init_test_session(conn, session_of(user))
```

New: the kit's conn case, and the product's sign-in named once for the web
kit, which `Lagrange.TestKit.SignIn` and the route and journey kits call.

```elixir
defmodule MyAppWeb.ConnCase do
  use LagrangeTestKit.ConnCase, repo: MyApp.Repo, endpoint: MyAppWeb.Endpoint
end

# config/test.exs
config :lagrange_test_kit_web, sign_in: {MyAppWeb.ConnCase.SignIn, :sign_in}
```

`MyAppWeb.ConnCase.SignIn.sign_in/2` is the old function's body, moved. A
product on the platform accounts (`lagrange_web_kit`) names nothing: the kit
writes that session itself.

Worked example:

```elixir
# before
test "the owner sees the orders page", %{conn: conn} do
  conn = conn |> sign_in(owner!()) |> get(~p"/orders")
  assert html_response(conn, 200) =~ "Orders"
end

# after
test "the owner sees the orders page", %{conn: conn} do
  conn = conn |> Lagrange.TestKit.SignIn.sign_in(owner!()) |> get(~p"/orders")
  assert html_response(conn, 200) =~ "Orders"
end
```

A LiveView test mounts with `live_as(conn, member, path)` from the same
module instead of a local `defp open` that signs in and calls `live/2`.

## 3. Application configuration in a test

Old: a helper over `Application.put_env` that restores the value in
`on_exit` and must refuse an async module, because the value is the node's.

```elixir
setup context do
  with_app_env(context, :accounting_checks, [ScriptedCheck])
end
```

New: `with_config/2` (or the `config` tag). The value belongs to the test and
the processes it starts, so the module runs async. The code under test reads
the key through `LagrangeApp.Config` (or `Lagrange.Config`), not
`Application.get_env/2`; a key read by a dependency or a build tool stays on
the old helper.

```elixir
setup do
  with_config(:my_app, accounting_checks: [ScriptedCheck])
end

# or, for one test
@tag config: [my_app: [accounting_checks: [ScriptedCheck]]]
test "a scripted check runs" do
  ...
end
```

OS variables move the same way: `System.put_env/2` becomes `with_env/1`.

## 4. Ports and fakes

Old: a per-test override table (`MyApp.PortOverride.put/2`) or a setter on
the port module (`use_implementation/1`) that writes node-wide state.

```elixir
setup do
  MyApp.Mailer.use_implementation(QuietMailer)
  on_exit(fn -> MyApp.Mailer.use_implementation(nil) end)
end
```

New: the port is listed once in `config :lagrange_test_kit, ports:`, read
through `LagrangeApp.Port`, and each test binds its fake.

```elixir
test "a digest is sent once" do
  test = self()
  expect_port(:mailer, fn message -> send(test, {:sent, message}); :ok end, 1)
  MyApp.Digest.send!()
  assert_received {:sent, %{subject: "digest"}}
end

test "a quiet mailer accepts anything" do
  stub_port(:mailer, QuietMailer)
  assert MyApp.Digest.send!() == :sent
end
```

## 5. Seeding rows: `seed!/2` to `seed!/3`

Old: `LagrangeTestKit.Seed.seed!/2` with the tenant written into the
attributes by a product helper.

```elixir
LagrangeTestKit.Seed.seed!(MyApp.Sales.Order, Map.put(attrs, :tenant_id, tenant))
```

New: `seed!/3` takes the tenant as an option. It sets the multitenancy
attribute and, for a table row-level security binds, writes the row as that
tenant, so the seed passes the same policy a read does (`testing/FR-1087`).
A tenant resource seeded without `tenant:` raises, naming the option.

```elixir
order = seed!(MyApp.Sales.Order, [number: "1"], tenant: tenant)
```

`seed!` writes the row directly and runs no action. A test of what an action
does still calls the action.

## 6. Tenant isolation

Old: a shared macro that expands into one `describe` per resource, listing
the create and update input by hand.

```elixir
use MyApp.TenantIsolation

tenant_isolation_test resource: MyApp.Sales.Order,
  create: %{number: "1"},
  update: %{number: "2"}
```

New: one proof over the domains, which generates the inputs, seeds a row in
each of two tenants and checks every read, update and destroy keeps the
tenant (`testing/FR-296`); and one check that every read without a tenant
fails (`testing/FR-1086`).

```elixir
defmodule MyApp.TenantIsolationTest do
  use MyApp.DataCase
  alias LagrangeTestKit.TenantIsolation

  test "every tenant resource keeps its tenant" do
    TenantIsolation.assert_isolated([MyApp.Sales, MyApp.Files],
      skip: [{MyApp.Sales.Ledger, "one row per company; covered by ledger_test.exs"}]
    )
  end

  test "every read without a tenant fails" do
    TenantIsolation.assert_tenant_required([MyApp.Sales, MyApp.Files])
  end
end
```

The proof prints each resource it skipped and why; a skip is a reason in the
test, not a missing line.

## 7. Committed rows and real schemas

Old: a `use MyApp.Concurrent` that checks out an unboxed connection and
deletes the rows it remembered.

New: tag the module and let the case open the connection and clean by key.

```elixir
defmodule MyApp.LockTest do
  use MyApp.DataCase
  @moduletag :committing

  test "two sessions wait on one row" do
    tenant = LagrangeTestKit.Database.committing_tenant(MyApp.Repo)
    row = MyApp.Repo.insert!(%MyApp.Lock{name: "a"})
    LagrangeTestKit.Database.committed(tenant, "locks", row.id)
    ...
    LagrangeTestKit.Database.delete_tenant!(MyApp.Repo, tenant)
  end
end
```

A test that needs the tenant schemas themselves tags `:real_schemas`.

## 8. Holding the old helpers while they go

A helper that has a kit replacement should not gain calls while the rest of
the suite moves. List each one in `.gatehouse.exs` with the replacement to
name, and hold its count in `retired_helpers.ceiling` beside `test.ceiling`:

```elixir
tests: [
  retired_helpers: [
    {"with_app_env:navigation_areas", {:call, :with_app_env, first: :navigation_areas},
     "LagrangeTestKit.Config.with_config/2"},
    {"tenant_isolation_test", {:call, :tenant_isolation_test}, "assert_isolated/2"},
    {"sign_in", {:call, MyAppWeb.ConnCase, :sign_in}, "Lagrange.TestKit.SignIn.sign_in/3"}
  ]
]
```

```
with_app_env:navigation_areas 3
tenant_isolation_test 24
# waits: sign_in until the conn case moves
```

A matcher is `{:call, name}` or `{:call, Alias, name}` (a call written
`name(...)`, piped, or through the alias), either with `first: atom`,
`{:defp, name}`, `{:use, Alias}`, or a regex per line. The `retired_helpers`
step of the product preset, and `Gatehouse.Tests.SuiteChecks`' `:retired`
check, count the calls in the test files outside `test/support`. A count
over its row fails; so does a test file the diff adds or changes that holds
more calls than on the base, even when another file lost one; so does a row
raised without `# change: <id>`. A row above the count is reported with the
lower value to write. A commented row is not checked until it is written
out (`testing/FR-1838`).

## RESHER's names

| RESHER today | Kit | Section |
| --- | --- | --- |
| `Resher.DataCase` (`setup_sandbox/1`, `errors_on/1`) | `use LagrangeTestKit.DataCase, repo: Resher.Repo` | 1 |
| `ResherWeb.ConnCase`, `sign_in/2` | `use LagrangeTestKit.ConnCase`, `Lagrange.TestKit.SignIn.sign_in/3` | 2 |
| local `defp open` / `defp sign_in` in screen tests | `Lagrange.TestKit.SignIn.live_as/4` | 2 |
| `ResherTest.Env.with_app_env/3,4` | `LagrangeTestKit.Config.with_config/2` | 3 |
| `Resher.PortOverride`, `use_implementation/1`, `use_areas/1`, `use_catalog/1` | `stub_port/2`, `expect_port/3` | 4 |
| `LagrangeTestKit.Seed.seed!/2` in `test/support/build.ex` | `seed!/3` with `tenant:` | 5 |
| `ResherTest.TenantIsolation.tenant_isolation_test` | `assert_isolated/2`, `assert_tenant_required/2` | 6 |
| `ResherTest.Concurrent`, `ResherTest.CommittedRows` | `@moduletag :committing`, `:real_schemas` | 7 |
| `@tag criterion:` with `ResherGates.CriterionFormatter` | `scenario_tags: [:scenario, :criterion]`, `scenario_results:` | 0 |
