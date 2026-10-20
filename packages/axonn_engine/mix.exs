defmodule AxonnEngine.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :axonn_engine,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      test_ignore_filters: [~r{promoted/(.*/)?support/}],
      start_permanent: false,
      deps: deps(),
      aliases: aliases(),
      lockfile: lockfile(),
      description:
        "The Axonn engine: the pipeline DSL, the behaviours a product implements " <>
          "and the runtime that runs them.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib mix.exs README.md usage-rules.md usage-rules LICENSE)
      ],
      docs: docs()
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp elixirc_paths(:test), do: ["lib", "dev/fakes", "test/support"]
  defp elixirc_paths(:dev), do: ["lib", "dev/fakes"]
  defp elixirc_paths(_), do: ["lib"]

  defp aliases, do: [test: [&test_in_container/1]]

  defp test_in_container(args) do
    app = Path.expand("../../apps/axonn", __DIR__)

    case System.get_env("AXONN_DB_HOST") do
      nil ->
        app_step(app, ["axonn.test.container", "--suite-dir", __DIR__ | args])

      _server ->
        provision(app, System.get_env("AXONN_TEST_DB_FRESH"))
        Mix.Task.run("test", args)
    end
  end

  defp provision(_app, "ready"), do: :ok

  defp provision(app, _named_server),
    do:
      app_step(app, [
        "do",
        "axonn.db.preflight",
        "+",
        "ecto.create",
        "--quiet",
        "+",
        "ecto.migrate",
        "--quiet"
      ])

  defp app_step(app, args) do
    {_, status} =
      System.cmd("mix", args,
        cd: app,
        env: [{"MIX_ENV", "test"}],
        into: IO.binstream(:stdio, :line)
      )

    if status != 0, do: System.halt(status)
  end

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:axonn_test_kit, path: "../../sdk/axonn_test_kit", only: :test},
      {:axonn_resource, path: "../axonn_resource", env: Mix.env()},
      {:axonn_platform, path: "../axonn_platform", env: Mix.env(), only: :test},
      {:spark, "~> 2.2"},
      {:ash, "~> 3.0"},
      {:picosat_elixir, "~> 0.2"},
      {:ash_postgres, "~> 2.0"},
      {:ash_state_machine, "~> 0.2"},
      {:ash_oban, "~> 0.8"},
      {:ash_json_api, "~> 1.4"},
      {:oban, "~> 2.19"},
      {:phoenix_pubsub, "~> 2.1"},
      {:jason, "~> 1.2"},
      {:req, "~> 0.5"},
      {:solid, "~> 1.3"},
      {:yaml_elixir, "~> 2.11"},
      {:stream_data, "~> 1.0"},
      {:telemetry, "~> 1.0"},
      {:opentelemetry_api, "~> 1.5"},
      {:opentelemetry, "~> 1.7"},
      {:opentelemetry_process_propagator, "~> 0.3"},
      {:opentelemetry_ash, "~> 0.1.4"},
      {:opentelemetry_ecto, "~> 1.2"},
      {:opentelemetry_oban, "~> 1.2"}
    ]
  end

  defp docs do
    [
      main: "readme",
      extras: ["README.md", "usage-rules.md" | Path.wildcard("usage-rules/*.md")],
      groups_for_extras: ["Usage rules": ~r/usage-rules/],
      groups_for_modules: [
        Pipelines: [
          Axonn.Engine.Pipeline.Dsl,
          Axonn.Engine.Pipeline.Info,
          Axonn.Engine.Pipeline.Stage,
          Axonn.Engine.Artifacts.StageFields,
          Axonn.Engine.Declaration,
          Axonn.Engine.Executors.Model.Dsl,
          Axonn.Engine.Executors.Model.Info,
          Axonn.Engine.Executors.Model.RoleOptions
        ],
        Flows: [
          Axonn.Engine.Flow,
          Axonn.Engine.Flow.Info,
          Axonn.Engine.Flow.Step,
          Axonn.Engine.Flow.Context
        ],
        "Checks, tools and roles": [
          Axonn.Engine.Check,
          Axonn.Engine.Check.Context,
          Axonn.Engine.Check.Verdict,
          Axonn.Engine.Tool,
          Axonn.Engine.Tool.Context,
          Axonn.Engine.Roles.Role,
          Axonn.Engine.Invariant
        ],
        Seams: [
          Axonn.Engine.Lifecycle,
          Axonn.Engine.Restorable,
          Axonn.Engine.PromptSource,
          Axonn.Engine.ProfileSource,
          Axonn.Engine.Observer,
          Axonn.Engine.Observed
        ],
        "DSL entities": ~r/^Axonn\.Engine\.Pipeline\.Dsl\.(?!Verifiers|Transformers|Extension)/,
        "Compile-time checks": ~r/\.Dsl\.(Verifiers|Transformers|Extension)/
      ]
    ]
  end
end
