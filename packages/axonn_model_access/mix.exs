defmodule AxonnModelAccess.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :axonn_model_access,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      deps: deps(),
      aliases: aliases(),
      lockfile: lockfile(),
      description:
        "Axonn model access: the model CLI and its driver, tiers, pins, providers, " <>
          "tenant keys and consumption, behind the engine's harness and models ports.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib mix.exs README.md usage-rules.md usage-rules LICENSE)
      ],
      docs: docs()
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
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

  defp provision(app, "1"),
    do:
      app_step(app, ["do", "axonn.db.roles", "+", "ecto.migrate", "--quiet", "+", "axonn.db.own"])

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

  defp docs do
    [
      main: "readme",
      extras: ["README.md", "usage-rules.md" | Path.wildcard("usage-rules/*.md")],
      groups_for_extras: ["Usage rules": ~r/usage-rules/],
      groups_for_modules: [
        Domain: [
          Axonn.ModelAccess,
          Axonn.ModelAccess.CredentialProblem,
          Axonn.ModelAccess.Credential,
          Axonn.ModelAccess.Tier,
          Axonn.ModelAccess.PlanCap,
          Axonn.ModelAccess.ImageModel,
          Axonn.ModelAccess.Changes.Validate
        ],
        "Engine ports": [
          Axonn.ModelAccess.EngineHarness,
          Axonn.ModelAccess.EngineHarness.Offline,
          Axonn.ModelAccess.EngineModels
        ],
        "Delegated CLI": [~r/^Axonn\.ModelAccess\.Cli/],
        Backend: [
          Axonn.ModelAccess.Backend,
          Axonn.ModelAccess.Backend.Availability,
          Axonn.ModelAccess.Backend.Refusal
        ],
        Models: [
          Axonn.ModelAccess.Catalog,
          Axonn.ModelAccess.Pins,
          Axonn.ModelAccess.Bounds,
          Axonn.ModelAccess.Providers,
          Axonn.ModelAccess.Seed
        ],
        "Funding and metering": [
          Axonn.ModelAccess.Funding,
          Axonn.ModelAccess.Consumption,
          Axonn.ModelAccess.Usage,
          Axonn.ModelAccess.InvocationIdentity
        ],
        Images: [~r/^Axonn\.ModelAccess\.Images/],
        Runtime: [Axonn.ModelAccess.Supervisor, Axonn.ModelAccess.Config]
      ]
    ]
  end

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps do
    [
      {:axonn_engine, path: "../axonn_engine", env: Mix.env()},
      {:axonn_platform, path: "../axonn_platform", env: Mix.env()},
      {:axonn_resource, path: "../axonn_resource", env: Mix.env()},
      {:ash, "~> 3.0"},
      {:picosat_elixir, "~> 0.2"},
      {:ash_postgres, "~> 2.0"},
      {:ash_state_machine, "~> 0.2"},
      {:ash_sandbox, "~> 0.1"},
      {:ex_sandbox,
       github: "FoundryStack/ex_sandbox",
       ref: "47d67114b064b476be104b7857926603f0e41983",
       override: true},
      {:phoenix_pubsub, "~> 2.1"},
      {:jason, "~> 1.2"},
      {:muontrap, "~> 2.0"},
      {:thousand_island, "~> 1.5"}
    ]
  end
end
