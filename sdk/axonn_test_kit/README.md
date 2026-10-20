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

Start the suite with `Axonn.TestKit.start(repos: [MyApp.Repo], sandbox: :manual)`
in `test/test_helper.exs`, and declare your cases with
`use Axonn.TestKit.DataCase, repo: MyApp.Repo` and
`use Axonn.TestKit.ConnCase, repo: MyApp.Repo, endpoint: MyAppWeb.Endpoint`.
Every test may then run `async: true`: configuration, OS variables, time and
port fakes belong to the test and the processes it starts, read through
`AxonnApp.Config`, `AxonnApp.Env`, `AxonnApp.Clock` and `AxonnApp.Port`.

## Surface

Each entry names the practice it serves, the hygiene rules it replaces and
its example under `test/examples/`. Anything not listed is internal.

<!-- surface:start -->
| Entry | Practice | Replaces | Example |
| --- | --- | --- | --- |
| `use Axonn.TestKit.DataCase` | owner-per-test | `shared_mode`, `on_exit_teardown` | `test/examples/data_case_test.exs` |
| `use Axonn.TestKit.ConnCase` | lowest-layer | `browser_test` | `test/examples/conn_case_test.exs` |
| `Axonn.TestKit.Config.with_config/2` | explicit-collaborators | `put_env` | `test/examples/with_config_test.exs` |
| `Axonn.TestKit.Config.without_config/2` | explicit-collaborators | `put_env` | `test/examples/with_config_test.exs` |
| `Axonn.TestKit.Env.with_env/1` | explicit-environment | `os_env` | `test/examples/with_env_test.exs` |
| `Axonn.TestKit.Clock.freeze/1` | a-clock-you-move | `wall_clock`, `sleep` | `test/examples/clock_test.exs` |
| `Axonn.TestKit.Clock.advance/1` | a-clock-you-move | `wall_clock`, `sleep` | `test/examples/clock_test.exs` |
| `Axonn.TestKit.Events.listen/1` | wait-on-events | `polls`, `sleep` | `test/examples/events_test.exs` |
| `Axonn.TestKit.Events.assert_event/2` | wait-on-events | `polls`, `sleep` | `test/examples/events_test.exs` |
| `Axonn.TestKit.Events.refute_event/2` | wait-on-events | `polls`, `sleep` | `test/examples/events_test.exs` |
| `Axonn.TestKit.Ports.stub_port/2` | explicit-collaborators | `process_internals`, `put_env` | `test/examples/ports_test.exs` |
| `Axonn.TestKit.Ports.expect_port/3` | explicit-collaborators | `process_internals`, `put_env` | `test/examples/ports_test.exs` |
| `Axonn.TestKit.Seed.seed!/2` | seed-state-directly | `action_chains` | `test/examples/seed_test.exs` |
| `@tag :quarantine` | quarantine-with-an-owner | `retry`, `skip` | `test/examples/quarantine_test.exs` |
| `Axonn.TestKit.start/1` | declared-tiers | `ad_hoc_excludes` | `test/test_helper.exs` |
<!-- surface:end -->
