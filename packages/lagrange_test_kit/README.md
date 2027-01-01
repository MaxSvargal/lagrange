# lagrange_test_kit

The test kit for an application on `lagrange_app`. Depend on it for tests only:

```elixir
{:lagrange_test_kit, "~> 0.1", only: :test}
```

and turn on the readers' test switches in `config/test.exs`, naming each port's
behaviour:

```elixir
config :lagrange_app, test_kit: true
config :lagrange_resource, test_kit: true
config :lagrange_test_kit, ports: [mailer: MyApp.Mailer]
```

`lagrange_resource`'s switch makes `Lagrange.Config` read a test's `with_config/2` value
wherever the product builds the package as a dependency (`testing/FR-056`). Without a switch
`use LagrangeTestKit.DataCase` raises and names the missing line.

Start the suite with `LagrangeTestKit.start_platform(product: MyApp.Product)` in
`test/test_helper.exs`, under the mix alias `test: "test --no-start"`, and declare your
cases with
`use LagrangeTestKit.DataCase, repo: MyApp.Repo` and
`use LagrangeTestKit.ConnCase, repo: MyApp.Repo, endpoint: MyAppWeb.Endpoint`.
Every test may then run `async: true`: configuration, OS variables, time and
port fakes belong to the test and the processes it starts, read through
`LagrangeApp.Config`, `LagrangeApp.Env`, `LagrangeApp.Clock` and `LagrangeApp.Port`.

A product whose production database separates an owner role from the application role
names both: `roles: [owner: "shop_owner", app: "shop_app"]` (and `grants: {Module, :function}`
when its grants differ from the default) in `LagrangeTestKit.start/1` or under
`config :lagrange_test_kit, LagrangeTestKit.Database`. The suite then runs as the application
role against tables the owner owns (`testing/FR-1182`).

A suite that writes to an object store gets one from the kit. Under `start/1` or
`start_platform/1`, pass `objects: {app, key}`. A suite that starts ExUnit itself calls
`LagrangeTestKit.objects_env(System.get_env())` once, after `ExUnit.start/1`. It returns the
`LAGRANGE_OBJECTS_*` variables (endpoint, region, key id, secret and a bucket of the run's own,
removed after the suite). The store is the one `LAGRANGE_OBJECTS_ENDPOINT` names, else the
development store on port 9002, else the kit's `lagrange-test-garage` container, so a host needs
no store variables of its own (`testing/FR-1581`).

A product moving its own test support onto the kit follows
[`guides/migrating-a-product.md`](guides/migrating-a-product.md): one worked
example per surface, from the old case, sign-in, configuration, port, seed and
isolation helpers to the kit's.

## Surface

Each entry names the practice it serves, the hygiene rules it replaces and
its example under `test/examples/`. Anything not listed is internal.

<!-- surface:start -->
| Entry | Practice | Replaces | Example |
| --- | --- | --- | --- |
| `LagrangeTestKit.start_platform/1` | owner-per-test | `sandbox` | `test/examples/start_platform_test.exs` |
| `use LagrangeTestKit.DataCase` | owner-per-test | `sandbox`, `sync_no_reason` | `test/examples/data_case_test.exs` |
| `use LagrangeTestKit.Shares` | owner-per-test | `sync_no_reason` | `test/examples/shares_test.exs` |
| `use LagrangeTestKit.ConnCase` | lowest-layer | `sandbox`, `sync_no_reason` | `test/examples/conn_case_test.exs` |
| `LagrangeTestKit.Database.committing_tenant/2` | owner-per-test | `sandbox` | `test/examples/committing_tenant_test.exs` |
| `LagrangeTestKit.Database.committed/3` | owner-per-test | `sandbox` | `test/examples/committing_tenant_test.exs` |
| `LagrangeTestKit.Database.delete_tenant!/2` | owner-per-test | `sandbox` | `test/examples/committing_tenant_test.exs` |
| `LagrangeTestKit.Database.tenant_table/0` | owner-per-test | `sandbox` | `test/examples/tenant_table_test.exs` |
| `LagrangeTestKit.Config.with_config/2` | explicit-collaborators | `put_env` | `test/examples/with_config_test.exs` |
| `LagrangeTestKit.Config.without_config/2` | explicit-collaborators | `put_env` | `test/examples/with_config_test.exs` |
| `LagrangeTestKit.Load.exunit/1` | wait-on-events | `sleep` | `test/lagrange_test_kit/load_test.exs` |
| `LagrangeTestKit.Load.repo/1` | wait-on-events | `sleep` | `test/lagrange_test_kit/load_test.exs` |
| `LagrangeTestKit.Property.runs/0` | declared-tiers |  | `test/lagrange_test_kit/property_tier_test.exs` |
| `LagrangeTestKit.Property.deadline/1` | declared-tiers |  | `test/lagrange_test_kit/property_tier_test.exs` |
| `LagrangeTestKit.Owner.allow/2` | explicit-collaborators | `put_env` | `test/lagrange_test_kit/owner_allow_test.exs` |
| `LagrangeTestKit.Env.with_env/1` | explicit-environment | `os_env` | `test/examples/with_env_test.exs` |
| `LagrangeTestKit.Clock.freeze/1` | a-clock-you-move | `wall_clock`, `sleep` | `test/examples/clock_test.exs` |
| `LagrangeTestKit.Clock.advance/1` | a-clock-you-move | `wall_clock`, `sleep` | `test/examples/clock_test.exs` |
| `LagrangeTestKit.Events.listen/1` | wait-on-events | `polls`, `sleep` | `test/examples/events_test.exs` |
| `LagrangeTestKit.Events.assert_event/2` | wait-on-events | `polls`, `sleep` | `test/examples/events_test.exs` |
| `LagrangeTestKit.Events.refute_event/2` | wait-on-events | `polls`, `sleep` | `test/examples/events_test.exs` |
| `LagrangeTestKit.Queries.own_count/3` | owner-per-test | `unscoped_count` | `test/examples/own_count_test.exs` |
| `LagrangeTestKit.Queries.written_here/0` | owner-per-test |  | `test/examples/own_count_test.exs` |
| `LagrangeTestKit.Queries.capture_queries/2` | wait-on-events |  | `test/examples/queries_test.exs` |
| `LagrangeTestKit.Queries.trace_queries/2` | wait-on-events |  | `test/examples/queries_test.exs` |
| `LagrangeTestKit.Ports.stub_port/2` | explicit-collaborators | `process_internals`, `put_env` | `test/examples/ports_test.exs` |
| `LagrangeTestKit.Ports.expect_port/3` | explicit-collaborators | `process_internals`, `put_env` | `test/examples/ports_test.exs` |
| `LagrangeTestKit.Seed.seed!/3` | seed-state-directly |  | `test/examples/seed_test.exs` |
| `LagrangeTestKit.TenantIsolation.assert_isolated/2` | lowest-layer |  | `test/examples/tenant_isolation_test.exs` |
| `LagrangeTestKit.TenantIsolation.assert_tenant_required/2` | lowest-layer |  | `test/examples/tenant_required_test.exs` |
| `LagrangeTestKit.Refusals.assert_forbidden/1` | lowest-layer |  | `test/lagrange_test_kit/refusals_test.exs` |
| `LagrangeTestKit.Refusals.assert_invalid/2` | lowest-layer |  | `test/lagrange_test_kit/refusals_test.exs` |
| `LagrangeTestKit.start/0` | owner-per-test | `sandbox` | `test/lagrange_test_kit/start_config_test.exs` |
| `Mix.Tasks.LagrangeTestKit.Fold.run/1` | lowest-layer |  | `test/mix/tasks/lagrange_test_kit.fold_test.exs` |
| `Mix.Tasks.LagrangeTestKit.HandLines.run/1` | declared-tiers |  | `test/mix/tasks/hand_lines_test.exs` |
| `@tag :quarantine` | quarantine-with-an-owner |  | `test/examples/quarantine_test.exs` |
| `LagrangeTestKit.ConnCase.as_owner/2` | lowest-layer |  | `test/examples/as_owner_test.exs` |
| `@tag :tmp_dir` | lifecycle-in-the-test | `tmp_dir` | `test/examples/tmp_dir_test.exs` |
| `LagrangeTestKit.Fixtures.once/2` | lifecycle-in-the-test | `setup_rebuilds` | `test/examples/fixtures_once_test.exs` |
| `LagrangeTestKit.start/1` | declared-tiers |  | `test/test_helper.exs` |
| `LagrangeTestKit.objects_env/1` | hermetic |  | `test/examples/objects_env_test.exs` |
| `Lagrange.Engine.Test.settle/2` | drain-once |  | `test/lagrange/engine/settle_test.exs` |
| `Lagrange.Engine.Test.Generators.run/1` | seed-state-directly |  | `test/lagrange/test_kit/given_names_test.exs` |
| `Lagrange.Engine.Test.Generators.project/1` | seed-state-directly |  | `test/lagrange/test_kit/given_names_test.exs` |
| `Lagrange.Platform.Test.settle/1` | drain-once |  | `test/lagrange/test_kit/settle_test.exs` |
<!-- surface:end -->
