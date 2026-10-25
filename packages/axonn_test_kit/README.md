# axonn_test_kit

The test kit for an application on `axonn_app`. Depend on it for tests only:

```elixir
{:axonn_test_kit, "~> 0.1", only: :test}
```

and turn on the readers' test switch in `config/test.exs`, naming each port's
behaviour:

```elixir
config :axonn_app, test_kit: true
config :axonn_test_kit, ports: [mailer: MyApp.Mailer]
```

Start the suite with `AxonnTestKit.start(repos: [MyApp.Repo], sandbox: :manual)`
in `test/test_helper.exs`, and declare your cases with
`use AxonnTestKit.DataCase, repo: MyApp.Repo` and
`use AxonnTestKit.ConnCase, repo: MyApp.Repo, endpoint: MyAppWeb.Endpoint`.
Every test may then run `async: true`: configuration, OS variables, time and
port fakes belong to the test and the processes it starts, read through
`AxonnApp.Config`, `AxonnApp.Env`, `AxonnApp.Clock` and `AxonnApp.Port`.

## Surface

Each entry names the practice it serves, the hygiene rules it replaces and
its example under `test/examples/`. Anything not listed is internal.

<!-- surface:start -->
| Entry | Practice | Replaces | Example |
| --- | --- | --- | --- |
| `use AxonnTestKit.DataCase` | owner-per-test | `shared_mode`, `on_exit_teardown` | `test/examples/data_case_test.exs` |
| `use AxonnTestKit.Shares` | owner-per-test | `shared_mode` | `test/examples/shares_test.exs` |
| `use AxonnTestKit.ConnCase` | lowest-layer | `browser_test` | `test/examples/conn_case_test.exs` |
| `AxonnTestKit.Database.committing_tenant/2` | owner-per-test | `shared_mode` | `test/examples/committing_tenant_test.exs` |
| `AxonnTestKit.Database.committed/3` | owner-per-test | `shared_mode` | `test/examples/committing_tenant_test.exs` |
| `AxonnTestKit.Database.delete_tenant!/2` | owner-per-test | `shared_mode` | `test/examples/committing_tenant_test.exs` |
| `AxonnTestKit.Config.with_config/2` | explicit-collaborators | `put_env` | `test/examples/with_config_test.exs` |
| `AxonnTestKit.Config.without_config/2` | explicit-collaborators | `put_env` | `test/examples/with_config_test.exs` |
| `AxonnTestKit.Env.with_env/1` | explicit-environment | `os_env` | `test/examples/with_env_test.exs` |
| `AxonnTestKit.Clock.freeze/1` | a-clock-you-move | `wall_clock`, `sleep` | `test/examples/clock_test.exs` |
| `AxonnTestKit.Clock.advance/1` | a-clock-you-move | `wall_clock`, `sleep` | `test/examples/clock_test.exs` |
| `AxonnTestKit.Events.listen/1` | wait-on-events | `polls`, `sleep` | `test/examples/events_test.exs` |
| `AxonnTestKit.Events.assert_event/2` | wait-on-events | `polls`, `sleep` | `test/examples/events_test.exs` |
| `AxonnTestKit.Events.refute_event/2` | wait-on-events | `polls`, `sleep` | `test/examples/events_test.exs` |
| `AxonnTestKit.Queries.capture_queries/2` | wait-on-events | `hand_attached_query_handler` | `test/examples/queries_test.exs` |
| `AxonnTestKit.Queries.trace_queries/2` | wait-on-events | `hand_attached_query_handler` | `test/examples/queries_test.exs` |
| `AxonnTestKit.Ports.stub_port/2` | explicit-collaborators | `process_internals`, `put_env` | `test/examples/ports_test.exs` |
| `AxonnTestKit.Ports.expect_port/3` | explicit-collaborators | `process_internals`, `put_env` | `test/examples/ports_test.exs` |
| `AxonnTestKit.Seed.seed!/2` | seed-state-directly | `action_chains` | `test/examples/seed_test.exs` |
| `@tag :quarantine` | quarantine-with-an-owner | `retry`, `skip` | `test/examples/quarantine_test.exs` |
| `AxonnTestKit.ConnCase.as_owner/2` | lowest-layer | `basic_auth_header` | `test/examples/as_owner_test.exs` |
| `@tag :tmp_dir` | lifecycle-in-the-test | `tmp_dir` | `test/examples/tmp_dir_test.exs` |
| `AxonnTestKit.start/1` | declared-tiers | `ad_hoc_excludes` | `test/test_helper.exs` |
| `Axonn.Engine.Test.settle/2` | drain-once | `platform_mechanics` | `test/axonn/engine/settle_test.exs` |
| `Axonn.Platform.Test.settle/1` | drain-once | `platform_mechanics` | `test/axonn/test_kit/settle_test.exs` |
<!-- surface:end -->
